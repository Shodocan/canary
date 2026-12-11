#!/bin/bash
# suite.sh [secao...]  -- dirigido da estação (usa ssh p/ o harness e o shim local p/ o cliente)
# Secoes: imb charm market house inbox
set -u
R=/games/tibia-sys32/run.sh
G=/games/tibia/zerobot-linux/run/agent/game.sh
PID=$(pgrep -f "zbgame-61" | head -1)
LOG=/games/tibia-sys32/suite-$(date -u +%H%M%S).log
SECS=${*:-imb charm market house inbox}

say() { echo; echo "### $*"; echo "### $*" >> "$LOG"; echo "### $*"; } 
op() { echo "--- op: $*" | tee -a "$LOG"; "$R" "$@" 2>&1 | tee -a "$LOG"; }
shim() { "$G" sh 61 "$@" 2>&1 | tail -2 | tee -a "$LOG"; }

echo "suite iniciada $(date -u) log=$LOG" | tee "$LOG"

for sec in $SECS; do
case "$sec" in
imb)
  say "IMBUEMENT: aplica no item equipado, mede efeito, decay e remocao"
  op mark IMB-SUITE
  op tp 32450 32200 7
  op imb-reset 3288
  op imb-skill
  op skills
  op imb-apply 52 0
  op skills
  op imb-list
  # fight mode: spawna e ataca pelo shim (cliente local)
  op charm-spawn Rat 9000
  CID=$(ssh tibia-server-lan "sudo -n docker exec otbr-server-1 grep -o \"id=[0-9]*\" /data/sys32/result.txt | head -1" 2>/dev/null | cut -d= -f2)
  [ -n "${CID:-}" ] && shim attack "$CID"
  echo "aguardando 75s para o decay (fora de PZ + em fight)" | tee -a "$LOG"
  sleep 75
  op imb-list
  op imb-clear 0
  op imb-list
  op skills
  ;;
charm)
  say "BESTIARY+CHARMS: kill conta, charm point no limiar, compra, ativa e proc"
  op mark CHARM-SUITE
  op charm-data
  op best-info 21 "Rat"
  op charm-add 500
  op charm-data
  op best-add "Rat 50"
  op charm-data
  op charm-buy 0 21
  op charm-act 0 21
  op charm-data
  op charm-spawn Rat 20000
  CID=$(ssh tibia-server-lan "sudo -n docker exec otbr-server-1 grep -o \"id=[0-9]*\" /data/sys32/result.txt | head -1" 2>/dev/null | cut -d= -f2)
  [ -n "${CID:-}" ] && shim attack "$CID"
  sleep 20
  echo "--- chat (proc do charm):" | tee -a "$LOG"
  "$G" sh 61 chat 15 2>&1 | tee -a "$LOG"
  ;;
market)
  say "MARKET: cria venda, lista, cancela, cria compra, expira e recupera"
  op mark MARKET-SUITE
  op mk-clear
  op mk-create sale 2160 10 100
  op mk-dump
  OID=$(ssh tibia-server-lan "sudo -n docker exec otbr-db-1 mariadb -ucanary -pcanary canary -N -e \"select max(id) from market_offers where player_id=(select id from players where name='Sys Tester');\"" 2>/dev/null | tail -1 | tr -d ' ')
  echo "offerId=$OID" | tee -a "$LOG"
  op mk-cancel "$OID"
  op mk-dump
  op mk-create buy 2160 5 50
  op mk-dump
  OID2=$(ssh tibia-server-lan "sudo -n docker exec otbr-db-1 mariadb -ucanary -pcanary canary -N -e \"select max(id) from market_offers where player_id=(select id from players where name='Sys Tester');\"" 2>/dev/null | tail -1 | tr -d ' ')
  op mk-expire "$OID2"
  sleep 4
  op mk-dump
  ;;
house)
  say "HOUSES: aluga (owner), entra, item no tile, sai, paga aluguel"
  op mark HOUSE-SUITE
  op hs-list 8
  HID=${HOUSE_ID:-}
  if [ -z "$HID" ]; then
    HID=$(ssh tibia-server-lan "sudo -n docker exec otbr-server-1 grep -o 'HS-LIVRE id=[0-9]*' /data/sys32/result.txt | head -1 | cut -d= -f2" 2>/dev/null)
  fi
  echo "houseId=$HID" | tee -a "$LOG"
  op hs-owner "$HID"
  op hs-enter "$HID"
  op hs-item "$HID" 2160
  op hs-exit "$HID"
  op hs-rent 0
  op save
  ;;
inbox)
  say "INBOX/STORE: entrega, dump, retirada"
  op mark INBOX-SUITE
  op in-dump "Sys Tester"
  op in-store 2160
  op in-dump "Sys Tester"
  op in-take 2160
  op in-dump "Sys Tester"
  op in-offline "Rook Sample" 2160 3
  op in-dump "Rook Sample"
  ;;
esac
done
echo; echo "suite terminou $(date -u)"; echo "log: $LOG"
