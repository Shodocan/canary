# Bestiary faltando nos 29 monstros do task board (task-47)

**Motivo.** O `taskboard-e2e-r1` mediu, no servidor live, que **29 monstros do catálogo do
Task Board não têm entrada no bestiary** (`BestiaryStars = 0`). Como todas as dificuldades do
bounty exigem `minimumStars >= 2` (`catalog.getPool`), esses 29 **nunca** podem ser sorteados
como task; e como `MonsterType:raceId()` deles devolve um id que **não está** em
`Game.getBestiaryList()`, o `player:isMonsterBestiaryUnlocked(raceId)` do caminho de kill
imprime `Monster race id not exists` a cada chamada crua.

**Não é** o mesmo defeito da task-42 (commit `c88d90176`): lá o ruído foi **calado** com cache
em `rules.lua`; aqui o problema é de **dado** — falta a entrada de bestiary no datapack.
Esta task **adiciona** as 29 entradas.

## TL;DR

| | |
|---|---|
| Monstros sem bestiary (catálogo do Task Board) | **29** |
| `Game.getBestiaryList()` antes | **745** race ids |
| Catálogo do Task Board antes | **774** monstros (com `raceId > 0`, sem `rewardBoss`) |
| Pools antes (beginner/adept/expert/master) | **154 / 451 / 477 / 232** — os 29 fora de todos |
| Estado depois do fix (medido) | `bestiaryList` **774** (= 745+29), catálogo 774, **sem-bestiary 0**; pools **158 / 456 / 489 / 256**; os 29 com `inList=true` e nos pools do próprio `stars` |
| Prova de kill | kill real por ataque em `Morguthis` (84) e `Jesse the Wicked` (763): contador sobe (1802→1804 e 0→1) e **0** `Monster race id not exists` na janela |
| Correção | `monster.raceId = <bossRaceId>` + bloco `monster.Bestiary { … }` nos 29 arquivos de monstro |
| Upstream | os 29 são **byte-idênticos** ao `opentibiabr/canary@main` → o buraco é herdado, não introduzido aqui |
| Backup | `/canary/backup-bestiarygaps-r1-20261211-094635.tar.gz` (29 arquivos originais) |
| Task | `task-47` (board) |

## 1. Causa técnica (com fonte no código)

Os 29 monstros são **bosses de bosstiary sem bestiary**. O datapack normalmente declara os dois
eixos em arquivos separados:

* `monster.raceId` → `registerMonsterType.raceId` → `mtype:raceId(id)`
  (`src/lua/functions/creatures/monster/monster_type_functions.cpp:680`). O **setter** faz duas
  coisas: grava `info.raceid` **e** chama `g_game().addBestiaryList(id, name)`.
* `monster.bosstiary` → `mtype:bossRaceId(id)` (`monster_type_functions.cpp:1788`) chama
  `g_ioBosstiary().addBosstiaryMonster(id, typeName)`, mas **NÃO** chama `addBestiaryList` —
  mesmo gravando `info.raceid = id`.

Consequências diretas:

1. `Monsters::getMonsterTypeByRaceId(raceId)` (`src/creatures/monsters/monsters.cpp:375`)
   procura o id **em `Game.getBestiaryList()`**. Sem a entrada, devolve `nullptr` →
   `PlayerFunctions::luaPlayerIsMonsterBestiaryUnlocked` (`player_functions.cpp:893`) chama
   `Lua::reportErrorFunc("Monster race id not exists")` e o Lua recebe `nil`.
2. `protocolgame.cpp:3480/3523/3653/9584/10503` montam a janela de bestiary a partir desse mesmo
   mapa → o monstro **não aparece** no bestiary do cliente.
3. `MonsterType::isBoss()` é `!info.bosstiaryClass.empty()` (`monsters.cpp:344`), então
   `Player::addBestiaryKill` sai cedo para bosses (`player.cpp:6660`). O contador **não some**:
   `IOBosstiary::addBosstiaryKill` → `player->addBestiaryKillCount(bossId, …)` usa **o mesmo
   storage** (`STORAGEVALUE_BESTIARYKILLCOUNT + race = 61305000 + race`,
   `src/utils/const.hpp:31`). Ou seja: o kill de boss **já acumulava** no contador que o
   bestiary lê — faltava só a entrada existir para o resto do sistema enxergar.

Por isso a correção **precisa** dos dois campos: `raceId` para registrar o id na lista de
bestiary (senão nada aparece e o erro continua) e o bloco `Bestiary` para `BestiaryStars`
(senão o monstro continua fora do pool, que exige `stars >= 2`).

## 2. Método (como os 29 foram fechados)

O harness server-side `/data/task20` (GlobalEvent `custom_task20_harness.lua`) executa um
payload quando existe o gatilho `/data/task20/run`. O op `audit-bestiary` do próprio
`taskboard-e2e-r1` (preservado em `result-audit1.txt` / `result-audit2.txt`) lista exatamente o
que precisamos:

```lua
local known = {} for _, rid in ipairs(Game.getBestiaryList()) do known[tonumber(rid)] = true end
for _, e in ipairs(T.catalog.entries) do if not known[e.raceId] then … end
```

Resultado: `catalogo=774 monstros; SEM bestiary=29` — a mesma lista nos dois arquivos. O
cruzamento 1:1 com o datapack (`grep -rl "bossRaceId = <id>"`) confirma que cada id é o
`bossRaceId` de um arquivo com `monster.bosstiary` e **sem** `monster.raceId`/`monster.Bestiary`.

Verificação independente: `comm -23 <(grep -rl monster.bosstiary .) <(grep -rl monster.Bestiary .)`
devolve 249 arquivos (todos os bosses de bosstiary do datapack); o catálogo só vê 29 deles porque
os outros 220 são `rewardBoss = true` e ficam fora do catálogo.

## 3. Critério de `stars` / `toKill` / `CharmsPoints`

* **`stars` pela faixa de HP do monstro**, com a moda dos 25 vizinhos de HP mais próximos entre
  os 749 monstros que já têm bestiary no datapack (contagem inteira dos vizinhos na tabela
  abaixo). Faixas resultantes: `< 350 → 2`, `350–2000 → 3`, `2000–20000 → 4`, `> 20000 → 5`.
* **`toKill`/`FirstUnlock`/`SecondUnlock`/`CharmsPoints`** pela convenção dominante do próprio
  datapack para cada `stars` (contagem sobre os 749 existentes):

  | stars | toKill | FirstUnlock | SecondUnlock | CharmsPoints | ocorrências no datapack |
  |---|---|---|---|---|---|
  | 2 | 500 | 25 | 250 | 15 | 148 |
  | 3 | 1000 | 50 | 500 | 25 | 276 |
  | 4 | 2500 | 100 | 1000 | 50 | 174 |
  | 5 | 5000 | 200 | 2000 | 100 | 49 |

* **`class`/`race`** pela natureza real do monstro, validada contra os pares já usados no
  datapack (`Elf`→Humanoid, `Pirate Corsair`→Human, `Mummy`→Undead, `Demon`→Demon,
  `Werewolf`→Lycanthrope, `Dragon Lord`→Dragon), e conferida em `tibia.gg` (tipo/natureza:
  Faraós, Minions dos Sete Impiedosos, Anões, Elfos, Foras-da-lei, Lycanthropes, Dragões,
  Mortos-vivos, Cultistas de Fafnar).
* **`Occurrence = 0`** (o valor dos 597 dos 749 arquivos existentes) — boss não tem "frequência
  de spawn" no sentido de prey.

Os três bosses de HP muito baixo (`Robby 155`, `Mornenion 190`, `Elvira 245`, `Jesse 280`) ficam
em `stars = 2` — a moda dos vizinhos nessa faixa é `2` (35–47 de 50), e é o degrau de entrada do
bounty. Os bosses de Inquisition e os de HP `>= 25000` ficam em `stars = 5` (moda `5` com 23–40
de 25–50 vizinhos).

## 4. A tabela (29 linhas)

`stars` escolhido, e a evidência do porte (HP + faixa dos 25 vizinhos + moda `n/N`):

| # | monstro | race | arquivo | classe | stars | toKill | charms | HP | faixa dos vizinhos | moda |
|---|---|---|---|---|---|---|---|---|---|---|
| 1 | Morguthis | 84 | `quests/ancient_tombs/morguthis.lua` | Undead | 4 | 2500 | 50 | 4800 | 3940–5900 | 4 (42/50) |
| 2 | Vashresamun | 85 | `quests/ancient_tombs/vashresamun.lua` | Undead | 4 | 2500 | 50 | 4000 | 3400–4800 | 4 (37/50) |
| 3 | Mahrdis | 86 | `quests/ancient_tombs/mahrdis.lua` | Undead | 4 | 2500 | 50 | 3900 | 3200–4500 | 4 (32/50) |
| 4 | Dipthrah | 87 | `quests/ancient_tombs/dipthrah.lua` | Undead | 4 | 2500 | 50 | 4200 | 3500–5000 | 4 (39/50) |
| 5 | Rahemos | 88 | `quests/ancient_tombs/rahemos.lua` | Undead | 4 | 2500 | 50 | 3700 | 3000–4300 | 4 (28/50) |
| 6 | Thalas | 89 | `quests/ancient_tombs/thalas.lua` | Undead | 4 | 2500 | 50 | 4100 | 3500–5000 | 4 (38/50) |
| 7 | Omruc | 90 | `quests/ancient_tombs/omruc.lua` | Undead | 4 | 2500 | 50 | 4300 | 3650–5200 | 4 (40/50) |
| 8 | Ashmunrah | 91 | `quests/ancient_tombs/ashmunrah.lua` | Undead | 4 | 2500 | 50 | 5000 | 4000–5900 | 4 (41/50) |
| 9 | Horestis | 713 | `quests/ancient_tombs/horestis.lua` | Undead | 4 | 2500 | 50 | 6000 | 5000–7200 | 4 (42/50) |
| 10 | Hellgorak | 403 | `quests/the_inquisition/hellgorak.lua` | Demon | 5 | 5000 | 100 | 25850 | 17300–32000 | 5 (42/50) |
| 11 | Madareth | 414 | `quests/the_inquisition/madareth.lua` | Demon | 5 | 5000 | 100 | 75000 | 27500–38000 | 5 (23/25) |
| 12 | Ushuriel | 415 | `quests/the_inquisition/ushuriel.lua` | Demon | 5 | 5000 | 100 | 31500 | 25000–38000 | 5 (32/34) |
| 13 | Golgordan | 416 | `quests/the_inquisition/golgordan.lua` | Demon | 5 | 5000 | 100 | 40000 | 27500–38000 | 5 (23/25) |
| 14 | Latrivan | 417 | `quests/the_inquisition/latrivan.lua` | Demon | 5 | 5000 | 100 | 25000 | 15000–30150 | 5 (40/50) |
| 15 | Annihilon | 418 | `quests/the_inquisition/annihilon.lua` | Demon | 5 | 5000 | 100 | 46500 | 27500–38000 | 5 (23/25) |
| 16 | Zugurosh | 434 | `quests/the_inquisition/zugurosh.lua` | Demon | 5 | 5000 | 100 | 90500 | 27500–38000 | 5 (23/25) |
| 17 | Foreman Kneebiter | 424 | `raids/foreman_kneebiter.lua` | Humanoid | 3 | 1000 | 25 | 570 | 450–800 | 3 (49/50) |
| 18 | Jesse the Wicked | 763 | `bosses/jesse_the_wicked.lua` | Human | 2 | 500 | 15 | 280 | 240–330 | 2 (35/50) |
| 19 | Robby the Reckless | 764 | `bosses/robby_the_reckless.lua` | Human | 2 | 500 | 15 | 155 | 105–200 | 2 (47/50) |
| 20 | Mornenion | 765 | `bosses/mornenion.lua` | Humanoid | 2 | 500 | 15 | 190 | 145–240 | 2 (45/50) |
| 21 | Elvira Hammerthrust | 766 | `bosses/elvira_hammerthrust.lua` | Humanoid | 2 | 500 | 15 | 245 | 190–290 | 2 (38/50) |
| 22 | Feroxa | 1149 | `quests/the_curse_spreads/feroxa.lua` | Lycanthrope | 5 | 5000 | 100 | 100000 | 27500–38000 | 5 (23/25) |
| 23 | The Shatterer | 1165 | `quests/ferumbras_ascension/bosses/the_shatterer.lua` | Demon | 5 | 5000 | 100 | 220000 | 27500–38000 | 5 (23/25) |
| 24 | Mazoran | 1186 | `quests/ferumbras_ascension/bosses/mazoran.lua` | Demon | 5 | 5000 | 100 | 290000 | 27500–38000 | 5 (23/25) |
| 25 | Zorvorax | 1375 | `quests/the_first_dragon/bosses/zorvorax.lua` | Dragon | 4 | 2500 | 50 | 10000 | 8500–18000 | 4 (46/50) |
| 26 | Kalyassa | 1389 | `quests/the_first_dragon/bosses/kalyassa.lua` | Dragon | 4 | 2500 | 50 | 10000 | 8500–18000 | 4 (46/50) |
| 27 | Sir Nictros | 1754 | `quests/grave_danger/bosses/sir_nictros.lua` | Undead | 5 | 5000 | 100 | 75000 | 27500–38000 | 5 (23/25) |
| 28 | Sister Hetai | 2104 | `quests/kilmaresh/sister_hetai.lua` | Human | 5 | 5000 | 100 | 25000 | 15000–30150 | 5 (40/50) |
| 29 | Neferi the Spy | 2105 | `quests/kilmaresh/neferi_the_spy.lua` | Human | 5 | 5000 | 100 | 28000 | 19200–38000 | 5 (44/48) |

Formato gravado em cada arquivo (os 29 usam `Occurrence = 0`, e o `Locations` é o lugar/quest do
boss):

```lua
monster.raceId = 84
monster.Bestiary = {
	class = "Undead",
	race = BESTY_RACE_UNDEAD,
	toKill = 2500,
	FirstUnlock = 100,
	SecondUnlock = 1000,
	CharmsPoints = 50,
	Stars = 4,
	Occurrence = 0,
	Locations = "Pits of Inferno (Tarpit Tomb).",
}
```

## 5. Baseline (antes do boot, medido no servidor live)

Tudo por dado, com o harness `/data/task20` (payload da task, `result-bg-r1.txt`) e o `Cmd Tester`:

| medida | antes |
|---|---|
| `Game.getBestiaryList()` | 745 ids |
| catálogo | 774 monstros |
| sem bestiary | **29** |
| `pool[beginner/adept/expert/master]` | 154 / 451 / 477 / 232 |
| `catalog.get(84)` | `inList=false stars=0`, fora dos 4 pools |
| kill real de um `Morguthis` spawned (golpe de ataque) | storage `61305000+84` **1801 → 1802** |

## 6. Prova depois do boot

Boot combinado no time, disparado só depois do teste discriminatório do `bakragore-wipe-r1`
(10:01:19Z) e com o `hunts-final-r1` usando a mesma janela:

```
$ ssh tibia-server-lan '~/tibia-server/save-restart.sh --now'
backup do /canary antes do restart...   /home/wdcas/tibia-server/backups/custom-20261211T100317Z.tar.gz
parando o container (SIGTERM: o onShutdown salva)...
save no shutdown confirmado
# docker inspect -> StartedAt=2026-12-11T10:03:33Z ; log: "OpenTibiaBR Canary server online! 10:03:39"
# nenhum erro de registro de monstro no boot (grep MonsterType/raceId: só os warnings antigos de loot)
```

Todas as medidas abaixo são por **dado**, com o mesmo harness `/data/task20` (ops `bg-*`) e o
`Cmd Tester`; evidência crua em `docs/reference/bestiary-gaps-prova/`.

### 6.1 O catálogo e a lista de bestiary

| medida | antes | depois |
|---|---|---|
| `Game.getBestiaryList()` | 745 ids | **774 ids** (+29) |
| catálogo do Task Board | 774 monstros | 774 monstros |
| monstros sem bestiary | **29** | **0** |
| `pool[beginner]` | 154 | **158** (+4) |
| `pool[adept]` | 451 | **456** (+5) |
| `pool[expert]` | 477 | **489** (+12) |
| `pool[master]` | 232 | **256** (+24) |

Os 29 com `inList=true`, `stars` do próprio porte e presença nos pools correspondentes
(`pos-fix-29.txt`, 29/29 linhas):

```
Morguthis              race=84    inList=true stars=4  beginner=false adept=false expert=true master=true
Foreman Kneebiter      race=424   inList=true stars=3  beginner=false adept=true  expert=true master=false
Jesse the Wicked       race=763   inList=true stars=2  beginner=true  adept=true  expert=false master=false
Hellgorak              race=403   inList=true stars=5  beginner=false adept=false expert=false master=true
… (29/29; recorte completo no arquivo de evidência)
```

Antes do fix, o mesmo `bg-info 84` devolvia `inList=false stars=0` e `beginner=… master=false`
para todos os quatro pools.

### 6.2 Kill real por ataque (o aceite do "golpe fatal")

Prova A/B fechada por marcadores no log (`MARK POS-BEFORE` / `MARK POS-AFTER`), com o monstro
spawnado com `maxHealth = 1` (senão o self-heal dele repõe HP e a barra engana) e morto por
**ataque** pelo shim (`attack <id>`), sem `/attr`:

| monstro | race | antes do kill | depois do kill | erros na janela |
|---|---|---|---|---|
| Morguthis | 84 | storage 1803 | **storage 1804** (`KILL-CHECK … inList=true stars=4 … kills=1804`) | **0** |
| Jesse the Wicked | 763 | storage 0 | **storage 1** (`KILL-CHECK … inList=true stars=2 … kills=1`) | **0** |

A janela de contagem inclui, de propósito, a chamada **crua**
`player:isMonsterBestiaryUnlocked(race)` que o `bg-kill` faz — é exatamente a chamada que
antes do fix imprimia `Error Description: Monster race id not exists` (era 1 evento por
chamada). Agora:

```
$ docker logs otbr-server-1 | awk '/MARK POS-BEFORE/{f=1} /MARK POS-AFTER/{f=0} f' \
    | grep -c 'Monster race id not exists'
0
```

`Jesse the Wicked` (race 763) é o caso mais sensível do lote: `stars = 2` o põe no pool do
`beginner` — o tier que o Task Board mais usa — e antes ele era 100% inelegível.

### 6.3 O contador de bestiary acumula no DB

`Player::addBestiaryKill` sai cedo para bosses (`isBoss()` = tem bosstiary, `player.cpp:6660`),
mas `IOBosstiary::addBosstiaryKill` grava no **mesmo** storage
(`STORAGEVALUE_BESTIARYKILLCOUNT + race = 61305000 + race`). Com a entrada de bestiary
existindo, o número passa a ser lido pelo bestiary e pelo cliente. Kill de prova + `say /save`:

```
$ mariadb canary -e 'select p.name, ps.key, ps.value from players p
    join player_storage ps on ps.player_id=p.id
   where p.name="Cmd Tester" and ps.key between 61305000 and 61306000'
Cmd Tester	61305084	1816     -- Morguthis (1801 antes do fix; 1802 no kill de baseline; 1804 no kill de prova; +12 da limpeza dos spawns)
Cmd Tester	61305763	1        -- Jesse the Wicked (0 -> 1 no kill de prova)
```

Ou seja: a entrada de bestiary **aparece** (lista de 774 + `getMonsterTypeByRaceId` resolve) e
**acumula** (contador no DB, chave lida pela janela de bestiary do cliente).

### 6.4 O que NÃO mudou

* `monster.raceId` novo é o mesmo número do `bossRaceId` → o eixo da bosstiary (raridade,
  boss points, boost do dia) fica idêntico; `isBoss()` continua `true`.
* Nenhum outro arquivo do datapack foi tocado; o catálogo continua com 774 monstros.
* Sem `rewardBoss` novo e sem mudança de spawn.

## 7. Rollback

```bash
ssh tibia-server-lan 'sudo -n docker exec otbr-server-1 sh -c \
  "cd /canary && tar xzf backup-bestiarygaps-r1-20261211-094635.tar.gz"'
# + um boot (monster types só carregam no boot; nada de /reload)
```

O harness `/data/task20` usado aqui foi o mesmo do `taskboard-e2e-r1`/`fix-r2`. O payload
deles foi restaurado no fim da task (`payload.lua` == `payload.lua.bak-task47`); o payload
desta task (ops `bg-*`) ficou em `/data/task20/payload-bg-task47.lua`, e os anteriores em
`payload.lua.bak-fixr2`/`payload.lua.bak-e2e-r1`.

Evidência crua: `docs/reference/bestiary-gaps-prova/` (`pos-fix-audit.txt`, `pos-fix-29.txt`,
`kill-morguthis-window.log`, `kill-jesse-window.log`, `db-bestiary-kills.txt`, `boot.txt`).

## 8. Fora de escopo (observado)

* `Goshnar's Megalomania` (sem sufixo de cor) tem só `goshnar's_megalomania_blue.lua` /
  `_green.lua` no datapack; o `Monster with name … not exist` (~2×/s) vem de lookup por nome, não
  de bestiary. Fica para outra task.
* Ids de `bossRaceId` duplicados em arquivos diferentes (`85`, `88`, `89`, `90`) — o catálogo
  deduplica por `raceId`, então só o primeiro nome entra. Não foi mexido aqui.
