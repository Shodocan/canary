#!/bin/bash
# run.sh <op...>  -> dispara o op no harness sys32 e imprime o resultado
set -eu
printf '%s' "$*" | ssh tibia-server-lan 'sudo -n docker exec -i otbr-server-1 sh -c "cat > /data/sys32/op.txt; rm -f /data/sys32/result.txt; echo run > /data/sys32/run"'
for i in $(seq 1 12); do
  sleep 1
  if out=$(ssh tibia-server-lan 'sudo -n docker exec otbr-server-1 cat /data/sys32/result.txt' 2>/dev/null) && [ -n "$out" ]; then
    printf '%s\n' "$out"
    exit 0
  fi
done
echo "TIMEOUT esperando /data/sys32/result.txt"
ssh tibia-server-lan 'sudo -n docker logs --tail 15 otbr-server-1' 2>&1 | tail -15
