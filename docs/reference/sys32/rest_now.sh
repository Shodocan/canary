#!/bin/bash
# rest_now.sh -- janela: confirma o resto do Market e roda charms/houses/inbox.
set -u
F=/games/tibia-sys32/runfast.sh
LOG=/games/tibia-sys32/rest-$(date -u +%H%M%S).log
log() { echo "[$(date -u +%H:%M:%S)] $*" | tee -a "$LOG"; }
op() { echo "--- $*" >>"$LOG"; "$F" "$@" >>"$LOG" 2>&1; }

log "esperando a VM"
ok=0
for i in $(seq 1 90); do
  if timeout 25 ssh -o ControlMaster=no -o ControlPath=none -o ConnectTimeout=8 -o BatchMode=yes tibia-server-lan 'true' 2>/dev/null; then ok=1; break; fi
  sleep 12
done
[ $ok -eq 1 ] || { log "VM nao voltou"; exit 1; }
log "VM respondeu na tentativa $i"

# char: mantem o que estiver em char.txt; se o char nao estiver online o payload
# cai para o primeiro online
log "== market: retomar/confirmar"
op mk-dump
op mk-clear
op mk-create sale 2920 5 40
op mk-dump
OID=$(grep -o "OFFER id=[0-9]*" "$LOG" | tail -1 | cut -d= -f2)
log "offer=$OID"
if [ -n "${OID:-}" ]; then
  op mk-expire "$OID"; sleep 5; op mk-dump
fi
# accept: compra a propria oferta
op mk-create sale 2920 5 30
op mk-dump
OID2=$(grep -o "OFFER id=[0-9]*" "$LOG" | tail -1 | cut -d= -f2)
log "offer2=$OID2"
[ -n "${OID2:-}" ] && op mk-accept "$OID2" 5
op mk-dump

log "== charm"
op charm-data
op best-info 21 "Rat"
op charm-add 600
op best-add "Rat 60"
op charm-data
op charm-buy 0 21
op charm-act 0 21
op charm-data

log "== house"
op hs-list 6
HID=$(grep -o "HS-LIVRE id=[0-9]*" "$LOG" | head -1 | cut -d= -f2)
log "house=$HID"
if [ -n "${HID:-}" ]; then
  op hs-owner "$HID"
  op hs-enter "$HID"
  op hs-item "$HID" 7876
  op hs-exit "$HID"
  op hs-rent 0
  op save
fi

log "== inbox"
op in-dump
op in-store 7876
op in-dump
op in-take 7876
op in-dump
op in-offline "Rook Sample" 7876 3
op in-dump "Rook Sample"
log "rest done"
