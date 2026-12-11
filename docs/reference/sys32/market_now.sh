#!/bin/bash
# market_now.sh -- catch-the-window: espera a VM responder, escolhe um char ONLINE
# e roda a bateria de Market (server-side, nao precisa de cliente).
set -u
F=/games/tibia-sys32/runfast.sh
S=/games/tibia-sys32
LOG=/games/tibia-sys32/market-$(date -u +%H%M%S).log
log() { echo "[$(date -u +%H:%M:%S)] $*" | tee -a "$LOG"; }
op() { echo "--- $*" >>"$LOG"; "$F" "$@" >>"$LOG" 2>&1; tail -3 "$LOG" | sed 's/^/    /'; }

log "iniciando catch-the-window (market)"
for i in $(seq 1 60); do
  out=$(timeout 100 "$F" online 2>/dev/null)
  if echo "$out" | grep -q "^ONLINE "; then
    log "janela em ${i}:"
    echo "$out" | grep "^ONLINE " | sed 's/^/    /' | tee -a "$LOG"
    CH=$(echo "$out" | grep "^ONLINE " | awk '{print $2}' | grep -v -x -e "Cmd Tester" | head -1)
    [ -z "$CH" ] && CH=$(echo "$out" | grep "^ONLINE " | awk '{print $2}' | head -1)
    log "char escolhido: $CH"
    timeout 40 ssh -o ControlMaster=no -o ControlPath=none -o ConnectTimeout=8 tibia-server-lan \
      "printf '%s' '$CH' | sudo -n docker exec -i otbr-server-1 sh -c 'cat > /data/sys32/char.txt'" 2>/dev/null
    op set-char "$CH"
    op base
    op mk-clear
    op mk-create sale 2920 10 100
    op mk-dump
    OID=$(grep -o "OFFER id=[0-9]*" "$LOG" | tail -1 | cut -d= -f2)
    log "offer=$OID"
    [ -n "$OID" ] && op mk-cancel "$OID"
    op mk-dump
    op mk-create buy 2920 5 50
    op mk-dump
    OID2=$(grep -o "OFFER id=[0-9]*" "$LOG" | tail -1 | cut -d= -f2)
    [ -n "$OID2" ] && op mk-expire "$OID2"
    sleep 4
    op mk-dump
    log "market done"
    exit 0
  fi
  sleep 15
done
log "sem janela apos 60 tentativas"
