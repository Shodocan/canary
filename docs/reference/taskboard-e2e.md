# Task Board — E2E, prova do fix do ruído de bestiary (task-42)

Documento de referência do Task Board custom do servidor. Cobre **o fluxo E2E
comandável**, **os números já medidos em produção** (pontos, exp, kills, weekly,
preferências), **o bug de ruído de bestiary e o fix**, e a pegadinha do card de
1 byte. Tudo primeiro-mão: obtido no container `otbr-server-1` (VM
`tibia-server`), sempre por

```
ssh tibia-server-lan 'sudo -n docker exec otbr-server-1 ...'
```

Repo canônico do custom: `/home/wdcas/tibia-server/canary` (branch `main`).
Os arquivos Lua vivem no **/canary do container** (camada gravável), não na
imagem — ver §7. Datas dos testes: 2026-12-11. O logger do servidor imprime a
data errada (`2026-11-12`) nos prefixos; a hora confere.

---

## 1. Como o E2E é dirigido (harness `/data/task20`)

O servidor é headless: não há GM logado e **não se usa `/reload`** (a VM congela).
O harness `/canary/data/scripts/globalevents/custom_task20_harness.lua`
(GlobalEvent 1x/s) executa `/data/task20/payload.lua` quando aparece o gatilho
`/data/task20/run`, apagando o gatilho antes (1 execução por gatilho). O op a
rodar vem do arquivo `/data/task20/op.txt`.

```bash
# dispara o op (ex.: noise-ab com 5 repetições)
ssh tibia-server-lan "sudo -n docker exec otbr-server-1 sh -c \
  'echo \"noise-ab 5\" > /data/task20/op.txt; echo run > /data/task20/run'"
# ~4 s depois: resultado em /data/task20/result-fix-r1.txt e no docker logs (prefixo [fixr1])
```

Ops existentes no payload: `online dump noise-ab fix-probe set-task spawn select
claim reroll give kills week-* pref-* card kv exp teleport heal setbp
deliver-all`. O `op.txt` é compartilhado entre agentes: salve/restaure se outro
estiver usando.

---

## 2. O que já está provado (e2e real no servidor live)

Fontes: `/data/task20/result-*.txt` (container). Char `Lf Alpha`
(id DB 5143; `player:getId()` no runtime retorna 268440599). Todas as ações
passaram pelo **wire real** (o mesmo caminho do cliente), não por chamada direta
de função.

| Prova | Evidência (result-*.txt) |
| --- | --- |
| claim de bounty ponta a ponta | `result-claim1`: `ACTION claimBounty=0x06 payloadBytes=1 unread=1`; `DELTA bp: 0 -> 8000 (+8000)`; `DELTA exp: 94917178 -> 101220778 (+6303600)`; `DELTA rerolls: 0 -> 1`; `DELTA taskState: 2 -> 0`; `DELTA taskCurrent: 309 -> 0` |
| nível subiu junto (exp creditada de verdade) | `result-pre-claim` level=180 → `result-after-claim` level=184, `bountyPoints=8000` |
| saldo é **cheio**, não 255 | KV `player.5143.task-board.general.bounty-points` = 9 bytes, tag `0x19`, double **8000.0** (§6) |
| kill real conta 1 a 1 | `result-post-loop`/`result-real1`: `current 0 -> 1`, `state 1` |
| 308 kills reais fecham a task | `result-bulk1`: `KILLS 308 race=1038(Glooth Golem)`; `DELTA taskState: 1 -> 2`; `DELTA taskCurrent: 1 -> 309` |
| reroll gasta e devolve pontos | `result-pf4`: `DELTA bp: 8000 -> 7990 (+-10)` (clearUnwanted); `result-rr3`: `8000 -> 7700 (+-300)` (unlockPreference) |
| tasks têm `pts=4000/8000` (dificuldades) e xp x20 | `result-after-claim`, `result-rr4d` (`pts=4000`, `pts=8000`, `pts=16000`) |
| weekly: escolha de dificuldade e entrega de itens | `result-wk1` `ACTION chooseWeeklyDifficulty=0x09`; `result-wk1d` `selectionPending=false any=0/3000 kills=5 items=6`; `result-wkr5` `deliverWeeklyItem` → `DELTA wpoints: 500 -> 2000`, `DELTA wseals: 20 -> 40`, `DELTA exp: +8614120`, `wItemsDone 0 -> 1` |
| preferência enviesa o sorteio (A/B) | `result-fix-r1` (op `pref-ab 981 300`): preferida 981 apareceu **109/900**, controle race 2 apareceu **0/900** (pool 477) |

`state`: 0 = selecionada/ativa, 1 = completa, 2 = entregue (observado no fluxo:
claim exige `state 2` e devolve `state 0`; 308 kills levam `state 1 -> 2`).

---

## 3. O bug de ruído (antes do fix)

`player:isMonsterBestiaryUnlocked(raceId)` — quando o `raceId` **não tem entrada
no bestiary** — não lança exceção: chama `Lua::reportErrorFunc("Monster race id
not exists")` e devolve `false`. Isso imprime um erro de Lua com traceback no
console a cada chamada.

O onKill do Task Board (`data/scripts/eventcallbacks/player/on_kill_taskboard.lua`
→ `rules.onMonsterKilled`) chama essa consulta em **todo kill**. Monstros cujo
único id é o `bossRaceId` da bosstiary (sem `monster.raceId` / `monster.Bestiary`
no datapack) caem nesse caso — ex.: Morguthis (`race 84`). Impacto: **só sujeira
de log**; o kill contava normal (o retorno `false` é justamente o esperado).

Medições no log do servidor (`docker logs otbr-server-1`): **1028** eventos
`Error Description: Monster race id not exists` (**2058** menções da string)
acumulados antes do fix. `Game.getBestiaryList()` tem **745** race ids; o
datapack tem **242** ids distintos de boss (`bossRaceId`) fora dessa lista.

---

## 4. O fix

Commit `c88d90176` — `fix(taskboard): nao consultar bestiary em race id sem
entrada (ruido de erro de Lua)`, em
`data/modules/scripts/taskboard/rules.lua` (+31/-1):

* novo `raceHasBestiary(raceId)`, com **cache** de `Game.getBestiaryList()`
  montado uma única vez (lazy) → set `[raceId] = true`;
* a consulta só sai quando `raceHasBestiary(raceId)` é verdadeiro:
  `if type(player.isMonsterBestiaryUnlocked) == "function" and raceHasBestiary(raceId) then ... pcall(...) end`
* resultado idêntico para quem tem bestiary; para quem não tem, `bestiaryUnlocked`
  fica `false` (mesmo valor de antes, sem a chamada que imprimia o erro).

Único call site no caminho de kill: `rules.lua:725`. (`find_fiend.lua:81` é spell,
fora do caminho.)

---

## 5. Prova A/B (antes/depois), no servidor live

O op `noise-ab N` faz, em sequência, com marcadores `MARK ...` no log:
`player:isMonsterBestiaryUnlocked(84)` × N (caminho **cru** = comportamento
antigo), × N em 1038 (com bestiary), e `Taskboard.onMonsterKilled(player, 84/1038)`
× N (caminho do **kill com o fix**). Contagem dos eventos de erro entre os
marcadores:

```bash
sudo -n docker logs otbr-server-1 > /tmp/x.log
# entre cada par de MARK, contar "Error Description: Monster race id not exists"
```

| Rodada | raw 84 ×N | raw 1038 ×N | kill 84 ×N (fix) | kill 1038 ×N |
| --- | --- | --- | --- | --- |
| fix-r1, 09:12:11Z (N=10) | **10 erros** | 0 | **0** | 0 |
| fix-r2, 09:25:21Z (N=5) | **5 erros** | 0 | **0** | 0 |

`result-fix-r1.txt` da rodada: `Game.getBestiaryList()=745
race84_no_bestiary=true race1038_no_bestiary=false`; `raw
isMonsterBestiaryUnlocked(84) -> nil`; a chamada com 1038 devolve `true` sem erro.
Ou seja: o erro é 1:1 com a chamada crua em race sem bestiary, e o caminho do
kill com o fix não emite nenhum.

Depois de ~30 min de container no ar com o fix, nenhuma ocorrência nova de
`Error Description: Monster race id not exists` no log.

---

## 6. Pegadinha do card (1 byte) × saldo (u32/double)

O **campo do card** no wire é **1 byte** (`wire.lua` → `msg:addByte(...)`), então
o card exibe no máximo **255**. O **saldo** não passa por esse byte: o claim faz
`state.general.bountyPoints = state.general.bountyPoints + task.bountyPoints`
(`rules.lua:785`, sem clamp) e o KV persiste um **número Lua (double)**; o
`sendResource` do cliente usa u32.

Prova (MariaDB `otbr-db-1`, tabela `kv_store`):

```
key_name = player.5143.task-board.general.bounty-points
value    = 9 bytes, hex 19000000000036BF40  → tag 0x19 (número) double 7990.0
```

Era **8000.0** logo após o claim (mesma chave, `...40BF40`) e virou 7990.0
depois do reroll de 10 pts — ou seja, o saldo guarda o valor **cheio**, enquanto
o card satura em 255. Não é bug: é limite do campo do card no protocolo; a
`bountyPointsMultiplier = 2000` (`settings.lua`) deixa a base estourar o byte de
propósito.

---

## 7. Deploy, backup e boot

* O `/canary` do container está na **camada gravável** do container; a **imagem
  não tem o custom** (`docker run --rm <img> grep raceHasBestiary
  /canary/.../rules.lua` → 0). Deploy = escrever no repo e `docker cp` para o
  container; vale no próximo boot (nada de `/reload`).
* `docker stop/start` **preserva** a camada. `--force-recreate` perde o custom:
  use `~/tibia-server/restore-custom.sh` a partir de
  `~/tibia-server/backups/custom-*.tar.gz`.
* `save-restart.sh` faz backup do `/canary` antes de parar; o backup
  `custom-20261211T090001Z.tar.gz` (09:00Z) **já contém o fix**.
* O fix **não precisou de boot novo**: o `rules.lua` no container tem mtime
  08:03:15Z, anterior ao start 09:00:17Z, e a rodada A/B 09:12/09:25 no processo
  live devolveu 0 erros.

---

## 8. Pendências

* Cobertura formal de weekly/preferências (hoje há prova de ações reais — §2 —
  mas sem bateria fechada como a de claim/reroll).
* UI: o card mostrando 255 com saldo em 8000 confunde; documentar/rotular na UI
  (o valor real aparece no `sendResource`).
