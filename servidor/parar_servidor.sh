#!/usr/bin/env bash
# Pede às salas para fecharem (os jogadores são desligados na hora).
cd "$(dirname "$0")/dados" 2>/dev/null || exit 0
for s in br 4x4 avulso; do [ -f "$s.json" ] && touch "$s.json.parar"; done; true
