#!/bin/bash
# runfast.sh <op...>  -- 1 ssh + 1 docker exec; polling DENTRO do container.
# Feito para janelas curtas da VM (o run.sh faz varios ssh e perde a janela).
set -u
OP="$*"
B64=$(printf '%s' "$OP" | base64 -w0)
timeout 90 ssh -o ControlMaster=no -o ControlPath=none -o ConnectTimeout=10 -o BatchMode=yes tibia-server-lan \
  "echo $B64 | base64 -d | sudo -n docker exec -i otbr-server-1 sh -c 'cat > /data/sys32/op.txt; rm -f /data/sys32/result.txt; echo run > /data/sys32/run; n=0; while [ \$n -lt 12 ]; do [ -f /data/sys32/result.txt ] && break; n=\$((n+1)); sleep 1; done; cat /data/sys32/result.txt 2>/dev/null'" 2>&1
echo "rc=$?"
