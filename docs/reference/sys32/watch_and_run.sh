#!/bin/bash
# watch_and_run.sh -- espera a VM ficar utilizavel, garante o char logado e roda a suite.
# Uso: watch_and_run.sh [secoes...]   (default: market imb)
set -u
S=/games/tibia-sys32
G=/games/tibia/zerobot-linux/run/agent/game.sh
SECS="${*:-market imb}"
LOG=/games/tibia-sys32/run-$(date -u +%H%M%S).log
SSH="ssh -o ControlMaster=no -o ControlPath=none -o ConnectTimeout=10 -o BatchMode=yes"
PID=$(pgrep -f "zbgame-61" | head -1)

log() { echo "[$(date -u +%H:%M:%S)] $*" | tee -a "$LOG"; }

log "iniciando; secoes=$SECS log=$LOG"
for i in $(seq 1 60); do
  # 1) VM responde?
  if ! timeout 30 $SSH tibia-server-lan 'true' 2>/dev/null; then
    log "tentativa $i: ssh fora"; sleep 25; continue
  fi
  st=$(timeout 40 $SSH tibia-server-lan 'sudo -n docker logs --tail 400 otbr-server-1 2>&1 | grep -c "server online"' 2>/dev/null | tail -1)
  log "tentativa $i: ssh OK, 'server online' no log = $st"
  if [ "${st:-0}" -lt 1 ]; then sleep 20; continue; fi

  # 1.5) diagnostico do login server (char list do meu char)
  ll=$(timeout 30 $SSH "curl -s -m 10 -X POST http://127.0.0.1:8088/login -H 'Content-Type: application/json' -d '{\"type\":\"login\",\"email\":\"@systest\",\"password\":\"test\"}' | head -c 400" 2>/dev/null)
  log "login-server: ${ll:0:160}"

  # 1.6) redeploy do payload/harness (a versao no container pode estar velha)
  scp -q -o ControlMaster=no -o ControlPath=none "$S/payload.lua" tibia-server-lan:/tmp/payload.lua 2>/dev/null && \
    timeout 40 $SSH tibia-server-lan 'sudo -n docker cp /tmp/payload.lua otbr-server-1:/data/sys32/payload.lua' 2>/dev/null && \
    log "payload redeployado" || log "AVISO: falha no redeploy do payload"

  # 2) char logado?
  ing=$($G sh 61 session 2>/dev/null | grep -o 'in_game=[01]' | cut -d= -f2)
  if [ "${ing:-0}" != "1" ]; then
    log "cliente fora do jogo; tentando login"
    ( cd /games/tibia/zerobot-linux && timeout 150 ./run/agent/game.sh login 61 "Sys Tester" @systest test >/tmp/wr-login.log 2>&1 )
    ing=$($G sh 61 session 2>/dev/null | grep -o 'in_game=[01]' | cut -d= -f2)
    log "apos login: in_game=${ing:-?}"
  fi
  if [ "${ing:-0}" != "1" ]; then sleep 20; continue; fi

  # 3) harness vivo?
  out=$(timeout 60 "$S/run.sh" base 2>/dev/null | tail -2)
  log "base: $(echo "$out" | tr '\n' ' ')"
  case "$out" in *"BASE char=Sys Tester"*)
      log "rodando suite: $SECS"
      timeout 900 "$S/suite.sh" $SECS >>"$LOG" 2>&1
      log "suite terminou"
      exit 0
      ;;
  esac
  sleep 20
done
log "desisti apos 60 tentativas"
