# Rotten Blood — `tainted heart` (43855) e `darklight heart` (43854)

Referência operacional do drop dos dois corações do Rotten Blood, do bug achado em
11/12/2026 e do que o servidor (não) implementa de "buff" dos bosses de sangue.

- Item ids: `43855` (tainted heart), `43854` (darklight heart) — `data/items/items.xml`
  (entradas CUSTOM de 08/12/2026; antes disso o NPC Altar pedia os itens que não existiam).
- Script do drop: `data/scripts/eventcallbacks/monster/rotten_blood_hearts.lua`
  (no servidor real: `/canary/data/scripts/eventcallbacks/monster/rotten_blood_hearts.lua`).
- NPC que consome: `data-otservbr-global/npc/altar.lua` (5 de cada + 50.000.000 gp → `BAG_YOU_COVET`).

## 1. Mecânica oficial (wiki)

[tibiadb — Tainted Heart](https://tibiadb.wiki/item/tainted-heart) e
[tibiadb — Darklight Heart](https://tibiadb.wiki/item/darklight-heart), seção *Notes*:

> "It is one of the materials required to perform a Crimson Offering and craft items
> of the Sanguine Set. Can be dropped by **anyone contributing to the kill of the
> monsters in the Rotten Blood Quest areas**, but only if they have **at least one
> Bakragore's Taint**. It will be dropped through the **Reward Container** system."

Ou seja: **não é loot de corpo** e não vem de boss — cai dos monstros das áreas, só com
`taints >= 1`, e a entrega é no Reward Container. O script segue exatamente isso (22 nomes
de monstros das áreas em `AREA_MONSTERS`, checagem de `rotten-blood-quest/taints` e
`addItemBatchToPaginedContainer` no container do dia).

Desvio conhecido: o script entrega só para o **corpse owner** (dono da maior parte do dano),
enquanto a wiki fala "anyone contributing". Em caçada solo é equivalente.

## 2. O bug (11/12/2026) — corações sumiam no relog

Sintoma reportado: "caçou ~1h e não dropou nenhum coração". **O callback estava ativo e
dropando**: há 22 linhas `[rotten-hearts] ... dropou ... para yang kai` no log
(4 em 09/12 01:36–02:02Z e 18 em 11/12 05:14–06:11Z, exatamente durante a caçada reclamada).

O que falhava era a **persistência**. O container do dia era criado com `os.time()`, que
devolve **segundos**, mas todo o sistema de reward do servidor usa **milissegundos**:

| uso | unidade | arquivo |
| --- | --- | --- |
| `systemTime()` (Lua) = `OTSYS_TIME()` | ms | `src/utils/tools.cpp:1626` |
| `getTimeMsNow()` | ms | `src/utils/tools.cpp:537` |
| `container:registerReward()` grava o DATE | ms | `src/lua/functions/items/container_functions.cpp:305-308` |
| `/addreward` cria o reward | ms | `data/scripts/talkactions/god/add_item_to_rewardchest.lua:37` |
| `Player::getReward` grava o DATE | id recebido | `src/creatures/players/player.cpp:2077` |
| **save do reward** | ms | `src/io/functions/iologindata_save_player.cpp` (`saveRewardItems`) |

`saveRewardItems` só grava o reward se `getTimeMsNow() - rewardId <= 7 dias`. Com o id em
segundos (~1,77e9) a diferença dava ~1,76e12 ms (≈20 dias) e o container **nunca entrava em
`player_rewards`** — o coração existia só na memória e morria no primeiro relog/restart.

Provas:
- `player_rewards` de `yang kai` (player 187): **0 linhas** com itemtype 43854/43855, contra
  1261 linhas de outros rewards (todos criados por caminho em ms).
- `player_items` do mesmo player: 2× 43854 + 2× 43855 — os 4 corações que ele chegou a
  coletar da bag (esses persistiram, como qualquer item de inventário).
- 22 drops no log ↔ 0 persistidos.

Consequência extra: no reboot de 11/12 06:27Z a bag do dia foi perdida (18 corações que
estavam nela), e os 18 foram creditados via `/addreward` (11 darklight + 7 tainted) quando
o player voltou — ver §5.

### Fix

`rewardDoDia()` passou a usar `systemTime()` (ms) com `MS_PER_DAY = 86400000`, ficando
igual ao resto do servidor. Um container por dia (00:00Z), como antes.

## 3. Chance

`HEART_CHANCE = 1500` em escala 1..100000 → **1,5% por coração por kill**, com **dois rolls
por kill** (um por coração) ⇒ **~2,97% por kill**.

Medição real (11/12, área Darklight, player 187): 18 corações em 44 min ⇒ ~12 kills/min e
**~24 corações/h**. Para o Altar (5+5) isso dá cerca de **meia hora de caçada por Bag You
Covet** (fora os 50kk).

Se quiser dobrar: `HEART_CHANCE = 3000` (~5,9%/kill, ~48/h). Escala 100000 = 100%.

## 4. A pergunta do "buff": o que o kill dos bosses de blood dá

**Oficial** ([tibia.gg — Rotten Blood](https://tibia.gg/en/wiki/rotten-blood), §2): cada um
dos quatro bosses aplica **1 Bakragore's Taint permanente**, sempre na mesma ordem,
independente do boss:

| taint | efeito |
| --- | --- |
| 1º | criaturas melee podem trocar de posição com o player (o tile pisca 2 s antes) |
| 2º | criaturas que morrem podem renascer como Bloodjaws (mais HP/dano/XP, sem loot) |
| 3º | criaturas podem te imobilizar (root) e adicionam um 4º elemento de dano |
| 4º | você toma **+14% de dano de todas as fontes** |
| 5º (matar Bakragore) | fortalece os quatro efeitos anteriores |

(A Bloodshade limpa os taints a cada 68 h.)

**No servidor**: existe **só o contador**, em KV — `data-otservbr-global/scripts/quests/rotten_blood_quest/creaturescripts_bosses_killed.lua:22-24`
(`kv:scoped("rotten-blood-quest"):set("taints", ...)`, teto 4) — e ele serve para:
1. liberar a entrada do Bakragore (`actions_entrances.lua:80-92`, exige `taints >= 4`);
2. ser a condição dos corações (`rotten_blood_hearts.lua`, `taints >= 1`).

Nenhum dos efeitos de combate acima está implementado (nada em
`data-otservbr-global/monster/quests/rotten_blood/*.lua` referencia taint), e **não existe
ícone/condition** para o taint de sangue.

**O lado "soul" (Soul War) tem, e por isso "aparece"**:
- XP por taint: `+4,5% / +9,2% / +14,1% / +19,2% / +24,6%` —
  `data/events/scripts/player.lua:583-593` + `data-otservbr-global/lib/quests/soul_war.lua:26-32`;
- chance do Bag You Desire `+10%/taint` — `soul_war.lua:1117-1126` +
  `data/libs/functions/monstertype.lua:47-49`;
- ícone/condição visível `CONDITION_GOSHNARTAINT` (35) — `soul_war.lua:1192-1197`
  (`setTaintIcon`), `src/creatures/creatures_definitions.hpp:149`.

**Resposta curta**: o kill de boss de blood dá "só" o Bakragore's Taint (gate de entrada +
pré-requisito dos corações). O efeito visível/bônus que ele associa a "soul" é XP do Soul
War por taint + ícone do taint — e isso o Rotten Blood nunca teve implementado. Não é um
buff que "não foi aplicado": não existe no datapack.

## 5. Operação

- Coletar: os corações vão para o **Reward Container** (janela de Reward). O NPC Altar usa
  `player:getItemCount()`, que **não** enxerga o reward chest — é preciso coletar antes de
  falar com o Altar.
- Restauração de 11/12: `/addreward darklight heart, 11, yang kai` e
  `/addreward tainted heart, 7, yang kai` (rodado por char god; o alvo precisa estar online).
- **Não usar `/reload scripts` nesta VM para isto**: o reload recarrega items+monsters+NPCs,
  a VM tem `limits.memory = 4GiB` e o guest entrou em thrash (stall de 06:14Z a 06:27Z, sem
  save de shutdown). Nesse episódio o shutdown não salvou: `MySQL error [2002]` ao salvar os
  3 players, e o último estado durável ficou sendo o save de 06:14:25Z. Preferir
  `docker stop -t 90` + `start` (save com folga) a `/reload`.

## 6. Validação e publicação

Prova de que o caminho em ms persiste (antes do fix, o mesmo caminho em segundos não
persistia): 11/12 06:28Z, após `/save`, `player_rewards` de 187 ganhou
`sid 1364 → itemtype 43854 x11` e `sid 1365 → itemtype 43855 x7` (as linhas creditadas na
§5). Antes: 22 drops e **0** linhas.

- Sintaxe validada com `luac -p`; boot de 11/12 06:27Z sem erro de Lua para o arquivo.
- Após o boot não houve novo drop `[rotten-hearts]` até o fechamento deste doc (o player
  relogou 06:27:42Z); o código do fix usa exatamente o mesmo par
  `player:getReward(id_em_ms, true)` + `addItemBatchToPaginedContainer` do `/addreward`,
  que é o caminho provado acima.
- Commit: `ed1a12c` (repo do servidor, `~/tibia-server/canary`), com `git add` explícito de
  `data/scripts/eventcallbacks/monster/rotten_blood_hearts.lua` e deste doc.
- Push: o `origin` é `opentibiabr/canary` (sem permissão de escrita para a conta usada).
  Publicado no fork `Shodocan/canary`, branch **`custom/rotten-blood-hearts`**.
