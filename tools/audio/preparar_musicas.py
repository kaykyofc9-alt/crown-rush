"""Converte as músicas oficiais (WAV original, fora do projeto) para OGG Vorbis.
Vitória: conversão direta, sem corte. Lobby: o final (que some até o silêncio) é misturado por
cima do começo, no compasso, para o loop não ter buraco; o jogo toca a introdução original uma
vez e depois volta sempre ao ponto impresso como loop_offset.
Uso: python tools/audio/preparar_musicas.py <pasta dos WAV> [arquivo.wav para ouvir a emenda]"""
import os, subprocess, sys, tempfile, wave
import numpy as np

AQUI = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "musica")
QUALIDADE = "6"          # Vorbis ~192 kb/s

def ler(p):
    w = wave.open(p); r = w.getframerate()
    return np.frombuffer(w.readframes(w.getnframes()), "<i2").reshape(-1, 2).astype(np.float32) / 32768, r

def gravar(p, x, r):
    w = wave.open(p, "wb"); w.setnchannels(2); w.setsampwidth(2); w.setframerate(r)
    w.writeframes((np.clip(x, -1, 1) * 32767).round().astype("<i2").tobytes()); w.close()

def ataques(x, r):
    p = r // 100; m = x.mean(1); n = len(m) // p          # passos de 10 ms
    e = np.log(np.sqrt((m[:n * p].reshape(n, p) ** 2).mean(1)) + 1e-3)
    on = np.maximum(np.diff(e, prepend=e[0]), 0)
    return on - on.mean()

def fase(on, ini, fim, batida):
    """Em que ponto do ciclo da batida caem os ataques desse trecho (vetor médio)."""
    t = np.arange(ini, fim)
    v = np.sum(np.maximum(on[ini:fim], 0) * np.exp(2j * np.pi * t / batida))
    return np.angle(v) / (2 * np.pi) * batida

def emendar(x, r):
    on = ataques(x, r); n = len(x); fim = len(on)
    # andamento: a frequência (60 a 180 por minuto) em que os ataques mais se repetem
    t = np.arange(1000, fim - 1000); a = on[1000:fim - 1000]
    cand = 100 * 60 / np.arange(60, 180, 0.02)
    nota = [abs(np.dot(a, np.exp(2j * np.pi * t / b))) for b in cand]
    batida = cand[int(np.argmax(nota))]
    # n - mistura tem de cair no compasso: as batidas do fim em cima das do começo
    alvo = (fase(on, fim - 1500, fim - 500, batida) - fase(on, 200, 1200, batida)) % batida
    m = min((m for m in range(380, 560)), key=lambda m: (min((fim - m - alvo) % batida, (alvo - fim + m) % batida) > 1.0, abs(m - 460)))
    k = m * (r // 100); n = fim * (r // 100)              # n no mesmo passo de 10 ms
    mistura = x[n - k:n] + x[:k]
    print("%.1f batidas por minuto, mistura de %.2f s, pico %.2f" % (6000 / batida, k / r, np.abs(mistura).max()))
    return np.concatenate([x[:n - k], mistura]), k / r

def ogg(x, r, nome):
    os.makedirs(AQUI, exist_ok=True)
    tmp = os.path.join(tempfile.gettempdir(), nome + ".wav"); gravar(tmp, x, r)
    sai = os.path.join(AQUI, nome + ".ogg")
    subprocess.run(["ffmpeg", "-y", "-v", "error", "-i", tmp, "-c:a", "libvorbis", "-q:a", QUALIDADE, "-map_metadata", "-1", sai], check=True)
    os.remove(tmp); print(nome, "%.1f s, %.2f MB" % (len(x) / r, os.path.getsize(sai) / 1e6))

if __name__ == "__main__":
    x, r = ler(os.path.join(sys.argv[1], "Wings of the Crown.wav"))
    y, volta = emendar(x, r)
    ogg(y, r, "lobby"); print("loop_offset=%.6f" % volta)
    if len(sys.argv) > 2:
        gravar(sys.argv[2], np.concatenate([y[-12 * r:], y[int(volta * r):int((volta + 12) * r)]]), r)
        e = np.concatenate([y[-12 * r:], y[int(volta * r):int((volta + 12) * r)]])
        print("volume na emenda (0,5 s):", [int(20 * np.log10(np.sqrt((e[i * r // 2:(i + 1) * r // 2] ** 2).mean()) + 1e-9)) for i in range(48)])
    v, r = ler(os.path.join(sys.argv[1], "Crown of Victory.wav")); ogg(v, r, "vitoria")
