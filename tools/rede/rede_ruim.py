"""Fica entre o jogo e o servidor e estraga a rede de proposito (UDP), para testar.
uso: python rede_ruim.py <porta que escuta> <porta do servidor> <atraso ms ida> <variacao ms> <perda %> [segundos]"""
import heapq, random, socket, sys, time, select
esc, srv, atraso, var, perda = int(sys.argv[1]), int(sys.argv[2]), float(sys.argv[3]), float(sys.argv[4]), float(sys.argv[5])
fim = time.time() + float(sys.argv[6]) if len(sys.argv) > 6 else 1e18
ent = socket.socket(socket.AF_INET, socket.SOCK_DGRAM); ent.bind(("127.0.0.1", esc)); ent.setblocking(False)
saidas, donos, fila, n = {}, {}, [], 0
while time.time() < fim:
    espera = min(0.02, max(0.0, fila[0][0] - time.time())) if fila else 0.02
    for s in select.select([ent] + list(donos), [], [], espera)[0]:
        try: dados, de = s.recvfrom(65535)
        except OSError: continue
        if s is ent:
            if de not in saidas:
                u = socket.socket(socket.AF_INET, socket.SOCK_DGRAM); u.bind(("127.0.0.1", 0)); u.setblocking(False)
                saidas[de] = u; donos[u] = de
            item = (saidas[de], dados, ("127.0.0.1", srv))
        else: item = (ent, dados, donos[s])
        if random.random() * 100 >= perda:
            n += 1; heapq.heappush(fila, (time.time() + max(0.0, random.gauss(atraso, var)) / 1000, n, item))
    while fila and fila[0][0] <= time.time():
        s, d, p = heapq.heappop(fila)[2]
        try: s.sendto(d, p)
        except OSError: pass
