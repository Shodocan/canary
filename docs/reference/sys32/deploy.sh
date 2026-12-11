#!/bin/bash
set -eu
TS=20261211-$(date -u +%H%M%S)
ssh tibia-server-lan "sudo -n docker exec otbr-server-1 sh -c 'mkdir -p /data/sys32'"
scp -q payload.lua tibia-server-lan:/tmp/payload.lua
scp -q custom_sys32_harness.lua tibia-server-lan:/tmp/custom_sys32_harness.lua
scp -q /games/tibia-build/canary/build/linux-release/bin/canary tibia-server-lan:/tmp/canary-sys32
ssh tibia-server-lan "
sudo -n docker cp /tmp/payload.lua otbr-server-1:/data/sys32/payload.lua &&
sudo -n docker cp /tmp/custom_sys32_harness.lua otbr-server-1:/canary/data/scripts/globalevents/custom_sys32_harness.lua &&
sudo -n docker exec otbr-server-1 sh -c 'cp -a /usr/bin/canary /canary/canary.bak-pre-sys32-$TS && echo Sys\ Tester > /data/sys32/char.txt && echo base > /data/sys32/op.txt' &&
sudo -n docker cp /tmp/canary-sys32 otbr-server-1:/usr/bin/canary &&
sudo -n docker exec otbr-server-1 sh -c 'chmod 755 /usr/bin/canary; ls -la /usr/bin/canary /data/sys32/ /canary/data/scripts/globalevents/custom_sys32_harness.lua'
"
