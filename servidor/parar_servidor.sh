#!/usr/bin/env bash
# Pede às salas para fecharem (os jogadores são desligados na hora).
cd "$(dirname "$0")/dados" 2>/dev/null || exit 0
for s in br.json 4x4.json avulso_*.json; do [ -f "$s" ] && touch "$s.parar"; done; true
