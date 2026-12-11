# Rate dos monstros melhorados (influenced / fiendish) e dust da Exaltation Forge

Levantamento de campo + patch de config, 11/12/2026. Escopo: **quantidade de
monstros melhorados no mundo** (influenced/fiendish) e o **dust por kill**.
Nada aqui altera loot, rates de XP ou a loja.

## TL;DR

| | antes | depois (proposto/aplicado) |
|---|---|---|
| `forgeInfluencedLimit` (`config.lua:186`) | 40000 | **28000** |
| `forgeFiendishLimit` (`config.lua:187`) | 4000 | **2800** |
| influenced vivos medidos | 40000 (48,23% dos monstros) | ver §6 |
| fiendish vivos medidos | 4000 (4,82%) | ver §6 |
| dust por kill de influenced | média 120 (20..300) | **inalterado** |
| dust por kill de fiendish | média 600 (300..900) | **inalterado** |

`forgeAmountMultiplier`, `forgeMinSlivers`/`forgeMaxSlivers` e
`forgeFiendishInterval*` **não** foram tocados: os dois primeiros não controlam
quantidade de monstro, e o intervalo não é rate de criação (ver §1.2).

---

## 1. O que cada parâmetro faz de verdade (fonte)

O comentário do `config.lua` diz "limit of influenced monsters that will be
created in interval type and time" (`config.lua:168-169`), o que sugere um
teto *por intervalo*. **O código diz outra coisa**: os dois limites são um
**teto simultâneo absoluto de monstros vivos no mundo**; quem é limitado por
tempo é só a *vida* do fiendish.

### 1.1 `forgeInfluencedLimit` / `forgeFiendishLimit` = teto simultâneo (world cap)

- leitura: `src/config/configmanager.cpp:264` (`FORGE_FIENDISH_CREATURES_LIMIT`
  ← `forgeFiendishLimit`, default 3) e `:266` (`FORGE_INFLUENCED_CREATURES_LIMIT`
  ← `forgeInfluencedLimit`, default 300).
- reposição: `Game::updateForgeableMonsters()` a cada 10 s
  (`src/game/game.hpp:65` `EVENT_MS = 10000`; agendado em `src/game/game.cpp:895`)
  chama `createFiendishMonsters()` **se** `fiendishMonsters.size() < limite` e
  `createInfluencedMonsters()` **se** `influencedMonsters.size() < limite`
  (`src/game/game.cpp:12128-12136`).
- os laços de criação enchem até o limite, sem qualquer referência a tempo:
  `src/game/game.cpp:12170-12199` (`createInfluencedMonsters`) e
  `:12139-12167` (`createFiendishMonsters`), abortando só por "sem progresso".
- um influenced também entra em runtime por `Game.addInfluencedMonster`, que
  **recusa** quando `size + 1 > limite` (`src/game/game.cpp:12209-12228`).
- morte repõe: influenced reagenda criação em 10 s (`game.cpp:12075`), fiendish
  em 270 s (`game.cpp:12093`); `updateForgeableMonsters` cobre o resto.
- o limite também é consultado no Lua: `ForgeMonster:exceededMaxInfluencedMonsters()`
  (`data/libs/systems/exaltation_forge.lua:200`).

**Consequência prática:** enquanto o limite for menor que a população elegível,
o mundo satura exatamente no limite. Baixar o limite baixa a densidade de
melhorados; *não* é um "rate de criação por segundo".

### 1.2 `forgeFiendishIntervalType` + `forgeFiendishIntervalTime` = tempo de vida/rotação

`Game::makeFiendishMonster` usa esses dois campos **só** para montar o
`finalTime` do agendador que troca o fiendish e o `timeToChangeFiendish`
(contador mostrado ao jogador): `src/game/game.cpp:12001-12031`, e a execução
da troca em `Game::updateFiendishMonsterStatus` → `game.cpp:12045-12051`.
Com `"minute"`/`"5"` o fiendish vive **300 s** e é rotacionado
(`updateFiendishMonsterStatus` limpa e chama `makeFiendishMonster` de novo).
Não existe relação entre esse intervalo e quantos influenced/fiendish existem.

### 1.3 `forgeMinSlivers` / `forgeMaxSlivers` **não** entram no dust

Eles sorteiam a **quantidade de slivers (item) dropada no loot** — e só fiendish
dropa: `src/creatures/monsters/monster.cpp:3416-3430`
(`ITEM_FORGE_SLIVER`, `uniform_random(minSlivers, maxSlivers)`).
O stack do influenced **não** vem deles: `Monster::configureForgeSystem`
sorteia `normal_random(1, 5)` para influenced e fixa **15** para fiendish
(`monster.cpp:3877` e `:3872`).

### 1.4 Dust por kill (fórmula real)

`ForgeMonster:onDeath` (`data/libs/systems/exaltation_forge.lua:43`), nos dois
ramos (party e solo), linhas `:102` e `:136`:

```lua
local amount = FORGE_DUST_MULTIPLIER * math.random(stack, forgeAmountMultiplier * stack)
```

- `forgeAmountMultiplier` = 3 (`config.lua:183`), teto do sorteio.
- `FORGE_DUST_MULTIPLIER = 20` (`exaltation_forge.lua:18`) — **custom local do
  container** (boost "task-11"), 20× sobre o nativo.
- stack do influenced ∈ {1..5} uniforme, do fiendish = 15 (ver §1.3).
- o dust é capado pelo dust level do personagem (`forgeMaxDust = 10000`,
  `config.lua:175`).

Ou seja: **o parâmetro que mexe em "quanto dust por kill" é
`forgeAmountMultiplier`** (e o multiplicador custom no Lua); o que mexe em
"quantos monstros melhorados" são os dois limites.

---

## 2. Medição em campo (ANTES do patch)

Método: harness server-side (GlobalEvent já carregado) gravando
`/data/forgecheck/rate.txt` no container, sem cliente e **sem reload**
(payload em `/data/cash71/payload.lua`, gatilho `/data/cash71/run`; receita em §7).

| horário (UTC) | monstros no mundo | influenced | fiendish | cap na memória | players |
|---|---|---|---|---|---|
| 2026-12-11 06:41:18 | 82933 | **40000 (48,23 %)** | **4000 (4,82 %)** | 40000 / 4000 | 6 |
| 2026-12-11 06:42:06 | 82933 | **40000 (48,23 %)** | **4000 (4,82 %)** | 40000 / 4000 | 6 |

Prova de que o limite (e não a população) é o que manda: o mundo fica **colado
no teto** (40000/40000 e 4000/4000) — mesma coisa que a evidência de 05/12
(`/data/forgecheck/p05-after.txt`: `influenced=40000 fiendish=4000`, 48,2 %,
com 82962 monstros), quando o teto passou de 300→20000→40000 por reload de
config. Ou seja, existem >40000 monstros elegíveis a forge.

Densidade relativa: **1 influenced a cada ~2,07 monstros** e
**1 fiendish a cada ~20,7 monstros**.

---

## 3. Tradução: quanto dust cai por kill hoje

Com `forgeAmountMultiplier = 3` e o boost 20×:

| alvo | stack | dust por kill | média |
|---|---|---|---|
| influenced | 1..5 (uniforme) | `20 × random(stack, 3·stack)` → 20..300 | **120** |
| fiendish | 15 | `20 × random(15, 45)` → 300..900 | **600** |

Confere com a medição empírica anterior no mesmo código
(`/data/forgecheck/p02-forge.txt`, 3000 kills por stack): influenced stack 2 →
média 79,23 (min 40, max 120); stack 5 → média 197,99 (min 100, max 300);
fiendish stack 15 → média 601,56 (min 300, max 900).

Dust esperado por **monstro morto em hunt** (influenced + fiendish ponderados
pela densidade): `0,4823 × 120 + 0,0482 × 600 ≈` **86,8 dust/monstro** hoje.
Com -30 % nas duas densidades cai para ~60,8, mantendo a média **por kill** de
melhorado igual (120/600).

O cap de dust do personagem é `forgeMaxDust = 10000` (`config.lua:175`), então
~83 kills de influenced enchem o cap de um char.

---

## 4. Tabela de parâmetros

### Densidade (quantos melhorados existem no mundo)

| parâmetro | valor atual | subir | descer | arquivo:linha |
|---|---|---|---|---|
| `forgeInfluencedLimit` | 40000 | mais influenced vivos (mais dust, mais HP no caminho) | menos influenced vivos | `config.lua:186` |
| `forgeFiendishLimit` | 4000 | mais fiendish vivos (dust alto + slivers) | menos fiendish vivos | `config.lua:187` |

### Dust por kill (não muda quantidade de monstro)

| parâmetro | valor atual | subir | descer | arquivo:linha |
|---|---|---|---|---|
| `forgeAmountMultiplier` | 3 | teto do sorteio de dust sobe (dust/kill maior) | dust/kill menor | `config.lua:183` |
| `FORGE_DUST_MULTIPLIER` (Lua, custom) | 20 | multiplica **todo** o dust (piso e teto) | idem para baixo | `exaltation_forge.lua:18`, usado em `:102` e `:136` |
| stack do influenced | `normal_random(1, 5)` (fixo no C++) | — | — | `monster.cpp:3877` |
| stack do fiendish | 15 (fixo no C++) | — | — | `monster.cpp:3872` |
| `forgeMaxDust` | 10000 | cap de dust do char sobe | cap desce | `config.lua:175` |

### Visual/rotina dos melhorados (não muda densidade nem dust/kill)

| parâmetro | valor atual | efeito | arquivo:linha |
|---|---|---|---|
| `forgeMinSlivers` / `forgeMaxSlivers` | 3 / 7 | slivers (item) dropados por fiendish | `config.lua:184-185`, `monster.cpp:3421-3430` |
| `forgeFiendishIntervalType` / `Time` | `"minute"` / `"5"` | vida do fiendish (300 s) até ser rotacionado | `config.lua:188-189`, `game.cpp:12001-12031` |

Efeito colateral de subir o stack/limite: influenced com stack alto ganham HP
(`applyStacks`: `1 + (15·stack + 35)/100`, `monster.cpp:3857-3863`) — stack 5
≈ 2,1× HP. Como o **teto** foi o que mudou, o HP individual não muda.

---

## 5. Patch proposto (1 linha cada) e o que ele afeta

```lua
-- config.lua:186-187
-forgeInfluencedLimit = 40000
-forgeFiendishLimit = 4000
+forgeInfluencedLimit = 28000
+forgeFiendishLimit = 2800
```

- `40000 × 0,70 = 28000` e `4000 × 0,70 = 2800` → **-30 %** de influenced e
  de fiendish vivos (o teto é o que estava saturado, §2).
- afeta: densidade de monstros melhorados por hunt e, proporcionalmente, o
  dust total recebido em caçada (-30 % no dust por monstro morto), sem mexer
  no dust **por kill** de melhorado (120/600).
- não afeta: loot/slivers por fiendish, XP, loot rate, loja.
- aplicado em 11/12/2026 06:41 UTC por `sed` ancorado nos dois valores únicos;
  backup em `/canary/backup-forge-rate-20261211-064156/config.lua`
  (md5 antes `6698f0c6245e03ff011bd0bc85eb82a1`, imediatamente depois da edição
  `d221db345af89458f1b16b146a28d422`). **Outros agentes editaram o mesmo
  `config.lua` depois** (md5 `21940b5123d0b418d503f64a36abfc8a` às 06:57 UTC);
  as duas linhas do forge continuam em 28000/2800 e o rollback abaixo usa o
  backup, não o md5.
- **exige restart** do `otbr-server-1` (`config.lua` só é lido no boot); não
  precisa de `/reload scripts`.

### O intervalo precisa mudar junto? Não

`forgeFiendishIntervalType`/`Time` não participam da contagem (ver §1.2). Com o
teto em 2800 o mundo volta a saturar nos 2800 em segundos após o boot, e a
rotação de 300 s do fiendish continua repondo na mesma proporção. Deixar
`"minute"`/`"5"` preserva o comportamento visível (contador/troca de fiendish)
sem interferir no efeito pedido.

---

## 6. Medição DEPOIS do patch (pós-restart)

Medido com o mesmo payload, mesma fonte (`/data/forgecheck/rate.txt`), através
dos boots de 11/12/2026 06:49→06:56 UTC (o `config.lua` foi editado às
**06:41:56 UTC**, antes de todos os boots — logo todo boot depois disso já lê
28000/2800; a edição precede inclusive o último boot):

| horário (UTC) | monstros no mundo | influenced | fiendish | cap na memória | players |
|---|---|---|---|---|---|
| 2026-12-11 06:49:54 | 82939 | **28000 (33,76 %)** | **2800 (3,38 %)** | 28000 / 2800 | 4 |
| 2026-12-11 06:51:02 | 82933 | 28000 (33,76 %) | 2800 (3,38 %) | 28000 / 2800 | 4 |
| 2026-12-11 06:53:05 | 82940 | 28000 (33,76 %) | 2800 (3,38 %) | 28000 / 2800 | 3 |
| 2026-12-11 06:56:08 | 82928 | 28000 (33,76 %) | 2800 (3,38 %) | 28000 / 2800 | 0 |
| 2026-12-11 06:56:47 | 82947 | 28000 (33,76 %) | 2800 (3,38 %) | 28000 / 2800 | 5 |

Resultado: influenced **48,23 % → 33,76 %** (−30,0 % relativo) e fiendish
**4,82 % → 3,38 %** (−29,9 %). O mundo saturou de novo no novo teto em segundos
após cada boot (a reposição é por tick, §1.1), o que confirma que o teto é o
que manda e que a mudança é determinística.

Densidade relativa depois: 1 influenced a cada ~2,96 monstros e 1 fiendish a
cada ~29,6. Dust esperado por monstro morto cai de ~86,8 para ~60,8 (o valor
**por kill de melhorado continua 120 / 600**).

---

## 7. Como medir de novo (sem cliente, sem reload)

O servidor é headless e não tem GM logado, mas já existe um GlobalEvent
"runner" carregado (`/canary/data/scripts/globalevents/custom_cash71_harness.lua`)
que executa `/data/cash71/payload.lua` quando o arquivo gatilho
`/data/cash71/run` existe. Para medir a densidade:

```bash
# 1) payload (o mesmo usado nesta medição)
ssh tibia-server-lan "sudo -n docker exec -i otbr-server-1 sh -c 'cat > /data/cash71/payload.lua'" < payload.lua
# 2) dispara e lê
ssh tibia-server-lan 'sudo -n docker exec otbr-server-1 sh -c ": > /data/cash71/run"'
sleep 3
ssh tibia-server-lan 'sudo -n docker exec otbr-server-1 cat /data/forgecheck/rate.txt'
```

Payload mínimo (lê `Game.getInfluencedMonsters()` / `Game.getFiendishMonsters()`
e o cap em memória, sem alterar nada):

```lua
local OUT = "/data/forgecheck/rate.txt"
local function count(t) local n = 0 for _ in pairs(t) do n = n + 1 end return n end
local fh = assert(io.open(OUT, "a"))
fh:write(string.format("%s | monsters=%d influenced=%d fiendish=%d | cap_inf=%s cap_fie=%s\n",
  os.date("%Y-%m-%d %H:%M:%S"), Game.getMonsterCount(),
  count(Game.getInfluencedMonsters()), count(Game.getFiendishMonsters()),
  tostring(configManager.getNumber(configKeys.FORGE_INFLUENCED_CREATURES_LIMIT)),
  tostring(configManager.getNumber(configKeys.FORGE_FIENDISH_CREATURES_LIMIT))))
fh:close()
```

O payload desta medição ficou guardado em
`/data/forgecheck/payload-forge-rate.lua` e o payload original do cash71 foi
**restaurado** ao fim (`/data/cash71/payload.lua`, md5 `06eacd0d...`, igual ao
backup `/data/cash71/payload.orig-cash71.lua`). Para medir de novo, instale o
payload de rate por cima do cash71 e depois restaure.

Alternativa sem tocar no cash71: adicionar um GlobalEvent próprio em
`/canary/data/scripts/globalevents/` — mas aí precisa de restart para carregar.
Um `/reload scripts` funciona, porém é o caminho que já congelou a VM (2 vCPUs).

---

## 8. Rollback

```bash
ssh tibia-server-lan 'sudo -n docker exec otbr-server-1 cp -p \
  /canary/backup-forge-rate-20261211-064156/config.lua /canary/config.lua'
ssh tibia-server-lan '~/tibia-server/save-restart.sh --now'   # único restart
```

---

## 9. Avisos / drift conhecido

- **`config.lua` é gitignored** (`.gitignore:384`) → o valor só existe no
  container; este doc é o registro versionado.
- **Drift perigoso:** o container tem o boost 20× em
  `data/libs/systems/exaltation_forge.lua` (`FORGE_DUST_MULTIPLIER = 20`) que
  **não está no repo** (`~/tibia-server/canary/data/libs/systems/exaltation_forge.lua`
  ainda é o nativo, 1×). Se um deploy copiar a versão do repo por cima, o dust
  por kill cai 20× de uma vez.
- `forgeMaxDust = 10000` (`config.lua:175`) é o teto de dust por personagem.
- Não usar `/reload scripts` com a VM sob carga (histórico de congelamento);
  preferir `~/tibia-server/save-restart.sh --now`.
- `config.lua` e os scripts vivem na **camada gravável do container** (o
  `/canary` não é bind-mount; só `/data` é volume). `docker stop/start` preserva;
  um `docker rm` + recreate volta ao que está na imagem (`ghcr.io/opentibiabr/canary:latest`)
  e **perde** o `config.lua` e os customs.
- 11/12/2026 houve uma sequência de boots entre 06:46 e 06:56 (outros agentes).
  A edição do `config.lua` é anterior a todos eles (06:41:56 UTC), então todos
  os boots desde então já rodaram com 28000/2800 — conferível pelo `cap_inf`
  das amostras em `/data/forgecheck/rate.txt`. **Não é preciso reiniciar de novo.**
