#!/bin/bash
# resume.sh -- quando a VM voltar: redeploy do payload, checagem do binario/harness,
# relogin do cliente de teste e (se pedido) suite completa.
# uso: resume.sh [deploy|login|suite|all]
set -u
S=/games/tibia-sys32
G=/games/tibia/zerobot-linux/run/agent/game.sh
D="ssh -o ControlMaster=no -o ControlPath=none -o ConnectTimeout=20 tibia-server-lan"

step() { echo; echo "### $*"; }

deploy() {
  step "deploy payload/harness"
  $D 'sudo -n docker ps --format "{{.Names}} {{.Status}}"' | tail -5
  scp -q -o ControlMaster=no -o ControlPath=none "$S/payload.lua" tibia-server-lan:/tmp/payload.lua
  scp -q -o ControlMaster=no -o ControlPath=none "$S/custom_sys32_harness.lua" tibia-server-lan:/tmp/h.lua
  $D "sudo -n docker cp /tmp/payload.lua otbr-server-1:/data/sys32/payload.lua && sudo -n docker cp /tmp/h.lua otbr-server-1:/canary/data/scripts/globalevents/custom_sys32_harness.lua"
  step "binario do container tem os bindings + diag?"
  $D 'sudo -n docker exec otbr-server-1 sh -c "grep -ac marketCreateOffer /usr/bin/canary; grep -ac LC-DIAG /usr/bin/canary; ls -la /usr/bin/canary /data/sys32/"'
  step "harness registrado no boot?"
  $D 'sudo -n docker logs --since 40m otbr-server-1 2>&1 | grep -c "\[sys32\]"'
}

login() {
  step "relogin do cliente de teste (slot 61)"
  pkill -f "zbgame-61" 2>/dev/null
  sleep 3
  cd /games/tibia/zerobot-linux
  ./run/agent/game.sh stop 61 2>&1 | tail -2
  ./run/agent/game.sh start 61 "Sys Tester" @systest 2>&1 | tail -2
  ./run/agent/game.sh login 61 "Sys Tester" @systest test 2>&1 | tail -2
  ./run/agent/game.sh sh 61 session 2>&1 | tail -1
}

case "${1:-all}" in
  deploy) deploy ;;
  login) login ;;
  suite) S=/games/tibia-sys32 $S/suite.sh ;;
  all) deploy; login; sleep 5; step "suite"; $S/suite.sh ;;
  *) echo "uso: resume.sh [deploy|login|suite|all]" ;;
esac
