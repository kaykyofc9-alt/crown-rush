class_name EscudoDados
extends RefCounted
## Balanceamento dos escudos energéticos (Núcleo de Escudo) e do drone Crow Lift.

enum Tipo { NENHUM, GUARD, BASTION, DOME }
const NOMES := ["", "Crow Guard", "Crow Bastion", "Crow Dome"]

# energia compartilhada pelos três escudos
const ENERGIA_MAX := 100.0
const ENERGIA_RECARGA := 12.0        # por segundo
const ENERGIA_ESPERA := 2.0          # segundos sem usar antes de recarregar
const ENERGIA_MIN_ATIVAR := 15.0
# consumo por segundo com o escudo ligado
const CONSUMO := [0.0, 5.0, 8.0, 12.0]
# resistência de cada escudo com integridade em 100% (pontos de dano)
const RESISTENCIA := [1.0, 300.0, 200.0, 120.0]
# integridade compartilhada (0..100%)
const INTEGRIDADE_RECUPERA := 10.0   # % por segundo
const INTEGRIDADE_ESPERA := 5.0      # segundos sem levar dano antes de recuperar
const RECARGA_QUEBRA := 6.0          # segundos sem poder ligar depois de quebrar
const RECARGA_TROCA := 0.25          # entre desligar e ligar outro

# formas (metros, a partir dos pés do dono; frente = -Z local)
const GUARD_RAIO := 1.3              # calota esférica: centro atrás do peito
const GUARD_RECUO := 0.3
const GUARD_MEIO_ANGULO := 48.0      # graus (abertura de ~90-100°, diâmetro ~2 m)
const GUARD_ALTURA := 1.05
const BASTION_RAIO := 1.2            # semicilindro de 180° na frente
const BASTION_ALTURA := 2.2
const DOME_RAIO := 1.4               # esfera em volta do corpo
const DOME_ALTURA := 0.9
# o personagem anda mais devagar segurando o escudo
const LENTIDAO := [1.0, 0.8, 0.7, 0.75]

# drone Crow Lift
const DRONE_ALTURA := 25.0
const DRONE_VELOCIDADE := 10.0
const DRONE_VIDA := 100.0
# sobe levando o personagem para a frente; o analógico escolhe a direção desde o começo
const DRONE_AVANCO := 4.5            # m/s sem mexer no analógico
const DRONE_DIRIGIR := 8.0           # m/s com o analógico no máximo
const DRONE_ACELERA := 14.0
const DRONE_RECARGA := 30.0
const DRONE_ATIVACAO := 0.35
const DRONE_RAIO_ACERTO := 0.55
const DRONE_TETO_FOLGA := 2.4        # espaço livre acima da cabeça para poder usar
