"""Painel do servidor do Crown Rush: liga, desliga e acompanha as salas pelo navegador.

    python servidor/painel.py [--porta 7399] [--ligar br,4x4]

Só atende ESTE computador (127.0.0.1); nunca coloque a porta do painel num túnel.
Cada sala é um processo separado do Godot. Só usa o que já vem no Python 3.8+.
"""
import argparse, atexit, collections, ctypes, json, os, secrets, signal, subprocess, sys, threading, time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

WIN = os.name == "nt"
AQUI = os.path.dirname(os.path.abspath(__file__))
JOGO = os.path.dirname(AQUI)
DADOS = os.path.join(AQUI, "dados")          # estado, registros e ajustes: fora do git
AJUSTES = os.path.join(DADOS, "salas.json")
CHAVE = secrets.token_urlsafe(24)            # muda a cada início; sem ela nada é ligado/desligado
LIMITES = {"porta": (1024, 65535), "participantes": (2, 100), "max_pessoas": (1, 100), "espera": (5, 600)}
REGISTRO_MAX = 2_000_000                     # bytes por sala; passou, guarda só o anterior


def achar_godot():
    g = os.environ.get("GODOT", "")
    if not g and WIN:
        g = os.path.join(JOGO, "..", "..", "Capa_Royale_Alpha_0_9_Projeto_Godot", ".tools", "android-build", "godot", "godot.exe")
    g = os.path.abspath(g or "/opt/crownrush/godot")
    if not os.path.isfile(g):
        sys.exit("Godot não encontrado em %s. Defina a variável GODOT com o caminho dele." % g)
    return g


# ------------------------------------------------------------------ medidas do computador
if WIN:
    from ctypes import wintypes as w
    k32 = ctypes.WinDLL("kernel32", use_last_error=True)
    k32.GetCurrentProcess.restype = w.HANDLE
    k32.SetThreadExecutionState.argtypes = [w.DWORD]
    k32.SetThreadExecutionState.restype = w.DWORD
    k32.CreateJobObjectW.restype = w.HANDLE
    k32.CreateJobObjectW.argtypes = [w.LPVOID, w.LPCWSTR]
    k32.SetInformationJobObject.argtypes = [w.HANDLE, ctypes.c_int, w.LPVOID, w.DWORD]
    k32.AssignProcessToJobObject.argtypes = [w.HANDLE, w.HANDLE]
    k32.GetProcessTimes.argtypes = [w.HANDLE] + [w.LPVOID] * 4
    k32.K32GetProcessMemoryInfo.argtypes = [w.HANDLE, w.LPVOID, w.DWORD]

    class Mem(ctypes.Structure):
        _fields_ = [("tam", w.DWORD), ("uso", w.DWORD)] + [(n, ctypes.c_uint64) for n in ("total", "livre", "a", "b", "c", "d", "e")]

    class MemProc(ctypes.Structure):
        _fields_ = [("tam", w.DWORD), ("falhas", w.DWORD)] + [(n, ctypes.c_size_t) for n in ("pico", "uso", "a", "b", "c", "d", "e", "f")]

    class Limite(ctypes.Structure):          # JOBOBJECT_EXTENDED_LIMIT_INFORMATION
        _fields_ = [("a", ctypes.c_int64), ("b", ctypes.c_int64), ("marcas", w.DWORD), ("c", ctypes.c_size_t), ("d", ctypes.c_size_t),
                    ("e", w.DWORD), ("f", ctypes.c_size_t), ("g", w.DWORD), ("h", w.DWORD), ("io", ctypes.c_uint64 * 6), ("m", ctypes.c_size_t * 4)]

    # as salas morrem junto com o painel, mesmo se ele for fechado à força
    GRUPO = k32.CreateJobObjectW(None, None)
    _l = Limite(marcas=0x2000)
    k32.SetInformationJobObject(GRUPO, 9, ctypes.byref(_l), ctypes.sizeof(_l))

    def tempos_cpu():
        a = [ctypes.c_uint64() for _ in range(3)]
        k32.GetSystemTimes(*[ctypes.byref(x) for x in a])
        ocioso, nucleo, usuario = [x.value for x in a]
        return ocioso, nucleo + usuario

    def memoria():
        m = Mem(tam=ctypes.sizeof(Mem))
        k32.GlobalMemoryStatusEx(ctypes.byref(m))
        return m.total, m.livre

    def do_processo(p):
        a = [ctypes.c_uint64() for _ in range(4)]
        k32.GetProcessTimes(int(p._handle), *[ctypes.byref(x) for x in a])
        m = MemProc(tam=ctypes.sizeof(MemProc))
        k32.K32GetProcessMemoryInfo(int(p._handle), ctypes.byref(m), m.tam)
        return (a[2].value + a[3].value) / 1e7, m.uso
else:
    def tempos_cpu():
        with open("/proc/stat") as f:
            v = [int(x) for x in f.readline().split()[1:9]]
        return v[3] + v[4], sum(v)

    def memoria():
        with open("/proc/meminfo") as f:
            m = {l.split(":")[0]: int(l.split()[1]) * 1024 for l in f}
        return m["MemTotal"], m["MemAvailable"]

    def do_processo(p):
        with open("/proc/%d/stat" % p.pid) as f:
            v = f.read().rsplit(")", 1)[1].split()
        return (int(v[11]) + int(v[12])) / os.sysconf("SC_CLK_TCK"), int(v[21]) * os.sysconf("SC_PAGE_SIZE")


# ------------------------------------------------------------------ salas
class Sala:
    def __init__(self, nome, cfg, ajustes):
        self.nome, self.cfg = nome, cfg
        self.aj = {k: v for k, v in ajustes.items() if k in LIMITES}
        self.proc = None
        self.quero = False
        self.aviso = ""
        self.trava = threading.RLock()
        self.estado = os.path.join(DADOS, nome + ".json")
        self.registro = os.path.join(DADOS, nome + ".log")
        self.falhas = self.partidas = 0
        self.volta_em = self.desde = 0.0
        self.cpu_ant = None
        self.cpu = self.ram = 0.0
        self.lendo = 0
        self.erros = 0

    def viva(self):
        return self.proc is not None and self.proc.poll() is None

    def ligar(self):
        with self.trava:
            self.quero = True
            self.falhas = 0
            self.aviso = ""
            if not self.viva():
                self._abrir()

    def _abrir(self):
        for a in (self.estado, self.estado + ".parar"):
            if os.path.exists(a):
                os.remove(a)
        if os.path.exists(self.registro) and os.path.getsize(self.registro) > REGISTRO_MAX:
            os.replace(self.registro, self.registro + ".1")
            self.lendo = 0
        cmd = [GODOT, "--headless", "--path", JOGO, "res://scenes/servidor.tscn", "--",
               "--config=" + os.path.join(AQUI, self.cfg), "--estado=" + self.estado]
        cmd += ["--%s=%s" % kv for kv in self.aj.items()]
        with open(self.registro, "ab") as f:
            f.write(("\n===== %s =====\n" % time.strftime("%d/%m/%Y %H:%M:%S")).encode())
            f.flush()
            self.proc = subprocess.Popen(cmd, stdout=f, stderr=subprocess.STDOUT, stdin=subprocess.DEVNULL, cwd=JOGO)
        if WIN:
            k32.AssignProcessToJobObject(GRUPO, int(self.proc._handle))
        self.desde = time.time()
        self.cpu_ant = None

    def desligar(self):
        """Pede para fechar (os jogadores são avisados); se não responder em 4 s, encerra."""
        with self.trava:
            self.quero = False
            if not self.viva():
                return
            open(self.estado + ".parar", "w").close()
            try:
                self.proc.wait(4)
            except subprocess.TimeoutExpired:
                self.proc.terminate()
                try:
                    self.proc.wait(5)
                except subprocess.TimeoutExpired:
                    self.proc.kill()
                    self.proc.wait(5)

    def vigiar(self):
        """1 vez por segundo: mede, e reabre quando a partida acaba ou o processo cai."""
        if not self.trava.acquire(blocking=False):
            return
        try:
            if self.viva():
                try:
                    c, self.ram = do_processo(self.proc)
                except OSError:
                    return
                agora = time.time()
                if self.cpu_ant:
                    self.cpu = 100.0 * (c - self.cpu_ant[0]) / max(agora - self.cpu_ant[1], 0.01)
                self.cpu_ant = (c, agora)
            elif self.quero and self.proc is not None:
                cod = self.proc.returncode
                if cod == 0:
                    self.partidas += 1
                    self.falhas = 0
                    self._abrir()
                elif cod == 2:
                    self.quero = False
                    self.aviso = "A porta UDP está ocupada ou é proibida. Troque a porta."
                else:
                    if self.volta_em == 0.0:
                        self.falhas = 1 if time.time() - self.desde > 300 else self.falhas + 1
                        self.aviso = "O servidor caiu (código %s), %dª vez seguida." % (cod, self.falhas)
                        self.volta_em = time.time() + min(2 ** self.falhas, 60)
                    if self.falhas >= 6:
                        self.quero = False
                        self.volta_em = 0.0
                        self.aviso += " Parei de tentar: veja o registro."
                    elif time.time() >= self.volta_em:
                        self.volta_em = 0.0
                        self._abrir()
            self._contar_erros()
        finally:
            self.trava.release()

    def _contar_erros(self):
        try:
            with open(self.registro, "rb") as f:
                f.seek(self.lendo)
                b = f.read(1_000_000)
        except OSError:
            return
        fim = b.rfind(b"\n") + 1
        self.lendo += fim
        self.erros += sum(1 for l in b[:fim].split(b"\n") if l.startswith((b"ERROR", b"SCRIPT ERROR", b"USER ERROR")))

    def ajustar(self, d):
        with TRAVA:
            self._ajustar(d)

    def _ajustar(self, d):
        novo = dict(self.aj)
        for k, v in d.items():
            if k not in LIMITES:
                raise ValueError("ajuste desconhecido")
            v = int(v)
            if not LIMITES[k][0] <= v <= LIMITES[k][1]:
                raise ValueError("%s vai de %d a %d" % (k, *LIMITES[k]))
            novo[k] = v
        for o in SALAS.values():
            if o is not self and o.valor("porta") == novo.get("porta", self.valor("porta")):
                raise ValueError("a sala %s já usa essa porta" % o.nome)
        self.aj = novo
        with open(AJUSTES + ".tmp", "w", encoding="utf8") as f:
            json.dump({s.nome: s.aj for s in SALAS.values()}, f, indent=1)
        os.replace(AJUSTES + ".tmp", AJUSTES)

    def valor(self, chave):
        if chave in self.aj:
            return self.aj[chave]
        with open(os.path.join(AQUI, self.cfg), encoding="utf8") as f:
            for l in f:
                k, _, v = l.partition("=")
                if k.strip() == chave:
                    return int(float(v.strip().strip('"')))
        return {"porta": 7350, "participantes": 8 if "4x4" in self.cfg else 50, "max_pessoas": 50, "espera": 45}[chave]

    def resumo(self):
        n = {}
        if self.viva():
            try:
                with open(self.estado, encoding="utf8") as f:
                    n = json.load(f)
                if time.time() - n.get("quando", 0) > 15:
                    n["travado"] = True
            except (OSError, ValueError):
                pass
        return {"nome": self.nome, "cfg": self.cfg, "ligada": self.viva(), "quero": self.quero, "aviso": self.aviso, "cpu": self.cpu if self.viva() else 0,
                "ram": self.ram if self.viva() else 0, "partidas": self.partidas, "erros": self.erros, "n": n, "aj": {k: self.valor(k) for k in LIMITES}}


SALAS = collections.OrderedDict()
TRAVA = threading.Lock()
PC = {"cpu": 0.0, "ram": 0, "total": 0, "nucleos": os.cpu_count()}


def vigia():
    ant = tempos_cpu()
    while True:
        time.sleep(1)
        if WIN:
            # com sala ligada o PC não dorme por falta de uso (a tela ainda pode apagar)
            k32.SetThreadExecutionState(0x80000001 if any(s.viva() for s in SALAS.values()) else 0x80000000)
        a = tempos_cpu()
        PC["cpu"] = 100.0 * (1 - (a[0] - ant[0]) / max(a[1] - ant[1], 1))
        ant = a
        PC["total"], livre = memoria()
        PC["ram"] = PC["total"] - livre
        for s in SALAS.values():
            try:
                s.vigiar()
            except Exception as e:           # o vigia não pode morrer por causa de uma sala
                s.aviso = "Painel: %s" % e


# ------------------------------------------------------------------ página
class Pedido(BaseHTTPRequestHandler):
    def log_message(self, *_):
        pass

    def _ok(self):
        # outro site aberto no navegador não pode falar com o painel (DNS trocado, formulário)
        return self.headers.get("Host", "") in ("127.0.0.1:%d" % PORTA, "localhost:%d" % PORTA)

    def _responder(self, corpo, tipo="application/json", cod=200):
        b = corpo if isinstance(corpo, bytes) else (corpo if isinstance(corpo, str) else json.dumps(corpo)).encode("utf8")
        self.send_response(cod)
        self.send_header("Content-Type", tipo + "; charset=utf-8")
        self.send_header("Content-Length", str(len(b)))
        self.send_header("Cache-Control", "no-store")
        self.send_header("X-Frame-Options", "DENY")
        self.end_headers()
        self.wfile.write(b)

    def do_GET(self):
        if not self._ok():
            return self._responder("não", "text/plain", 403)
        if self.path == "/":
            with open(os.path.join(AQUI, "painel.html"), encoding="utf8") as f:
                return self._responder(f.read().replace("@CHAVE@", CHAVE), "text/html")
        if self.headers.get("X-Chave") != CHAVE:
            return self._responder("não", "text/plain", 403)
        if self.path == "/estado":
            return self._responder({"pc": PC, "salas": [s.resumo() for s in SALAS.values()]})
        s = SALAS.get(self.path[len("/registro/"):]) if self.path.startswith("/registro/") else None
        if s:
            try:
                with open(s.registro, "rb") as f:
                    f.seek(max(os.path.getsize(s.registro) - 20000, 0))
                    return self._responder(f.read().decode("utf8", "replace"), "text/plain")
            except OSError:
                return self._responder("(ainda sem registro)", "text/plain")
        self._responder("não existe", "text/plain", 404)

    def do_POST(self):
        if not self._ok() or self.headers.get("X-Chave") != CHAVE:
            return self._responder("não", "text/plain", 403)
        try:
            n = int(self.headers.get("Content-Length", 0))
            if n > 4000:
                raise ValueError("pedido grande demais")
            d = json.loads(self.rfile.read(n) or b"{}")
            s = SALAS[d["sala"]]
            acao = d["acao"]
            if acao == "ajustar":
                s.ajustar(d["valores"])
            elif acao in ("ligar", "desligar", "reiniciar"):
                if acao != "ligar":
                    s.desligar()
                if acao != "desligar":
                    s.ligar()
            else:
                raise ValueError("ação desconhecida")
            self._responder({"ok": True})
        except (ValueError, KeyError, TypeError, OSError) as e:
            self._responder({"erro": str(e)}, cod=400)


class Servidor(ThreadingHTTPServer):
    daemon_threads = True
    allow_reuse_address = not WIN            # no Windows isso deixaria dois painéis na mesma porta


def fechar():
    fios = [threading.Thread(target=s.desligar) for s in SALAS.values()]
    [f.start() for f in fios]
    [f.join() for f in fios]


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--porta", type=int, default=7399)
    ap.add_argument("--ligar", default="", help="salas para ligar já: br,4x4")
    ap.add_argument("--br", default="local.cfg", help="configuração do battle royale")
    ap.add_argument("--quatro", default="4x4.cfg", help="configuração do 4x4")
    op = ap.parse_args()
    PORTA = op.porta
    GODOT = achar_godot()
    os.makedirs(DADOS, exist_ok=True)
    try:
        with open(AJUSTES, encoding="utf8") as arq:
            salvos = json.load(arq)
    except (OSError, ValueError):
        salvos = {}
    SALAS["br"] = Sala("br", op.br, salvos.get("br", {}))
    SALAS["4x4"] = Sala("4x4", op.quatro, salvos.get("4x4", {}))
    try:
        srv = Servidor(("127.0.0.1", PORTA), Pedido)
    except OSError:
        sys.exit("O painel já está aberto (porta %d)." % PORTA)
    atexit.register(fechar)
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(0))
    threading.Thread(target=vigia, daemon=True).start()
    for nome in filter(None, op.ligar.split(",")):
        SALAS[nome].ligar()
    print("Painel: http://127.0.0.1:%d   (Ctrl+C desliga tudo)" % PORTA, flush=True)
    try:
        srv.serve_forever()
    except KeyboardInterrupt:
        pass
