# Rotten Blood — `tainted heart` (43854) e `darklight heart` (43855)

Referência operacional do drop dos dois corações do Rotten Blood, do bug achado em
11/12/2026 e do que o servidor (não) implementa de "buff" dos bosses de sangue.

- Item ids (**oficial, conferido no tibiagg**): `43854` = tainted heart, `43855` = darklight
  heart. O `data/items/items.xml` do servidor tinha os dois com **nome trocado** (criados em
  08/12): corrigido em 11/12 junto com o resto deste fix.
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
`taints >= 1`, e a entrega é no Reward Container.

Cada coração é das áreas da sua região (mecânica informada pelo usuário via TibiaWiki; o
clone rolava os **dois** em qualquer um dos 22 monstros — divergência corrigida em 11/12):

| coração | áreas |
| --- | --- |
| **tainted heart** (43854) | Jaded Roots (Murcion) e Putrefactory (Ichgahal) |
| **darklight heart** (43855) | Darklight Core (Vemiath) e Gloom Pillars (Chagorz) |

Desvio conhecido: o script entrega só para o **corpse owner** (dono da maior parte do dano),
enquanto a wiki fala "anyone contributing". Em caçada solo é equivalente.

## 1.1 Onde caçar (áreas e monstros que dropam)

Extraído de `data-otservbr-global/world/otservbr-monster.xml` (820 pontos de spawn dos 22
nomes). Fora dessas faixas **não dropa nada**, mesmo com taint:

| área (boss) | faixa | z | monstros da lista → coração |
| --- | --- | --- | --- |
| Jaded Roots (Murcion) | x 33802–33937, y 31656–31764 | 13–15 | Mycobiontic Beetle, Bloated Man-Maggot, Oozing Corpus, Sopping Corpus → **tainted** |
| Putrefactory (Ichgahal) | x 33996–34129, y 31667–31760 | 14–15 | Oozing Carcass, Sopping Carcass, Rotten Man-Maggot, Meandering Mushroom (e `Mushroom`, invocado por Ichgahal) → **tainted** |
| Darklight Core (Vemiath) | x 33806–33937, y 31817–31919 | 14–15 | Darklight Construct, Darklight Emitter, Wandering Pillar, Converter → **darklight** |
| Gloom Pillars (Chagorz) | x 33993–34079, y 31815–31919 | 14–15 | Walking Pillar, Darklight Striker/Matter/Source, Darklight Emitter → **darklight** |
| (Bakragore / salas de boss) | x 32979–33079, y 32333–32398, z 15 | 15 | Echo Of Murcion/Ichgahal → **tainted**; Echo Of Vemiath/Chagorz → **darklight**; **Elder Bloodjaw** nasce em todas as salas → rola os **dois** |

Entradas (de fora): `actions_entrances.lua:2-18` — teleportes em (34092,31978,14),
(34093,32009,14), (34120,31978,14), (34117,32010,15); exige `access >= 5` (Bloodshade).

**Consequência prática**: para juntar 5+5 é preciso caçar **nas duas famílias de área**
(tainted em Jaded Roots/Putrefactory, darklight em Darklight Core/Gloom Pillars). `yang kai`
caçava em x 33813–33911, y 31818–31911, z 14 — Darklight Core, portanto **só darklight heart**.

## 2. O bug de persistência (11/12/2026) — corações sumiam no relog

Sintoma reportado: "caçou ~1h e não dropou nenhum coração". **O callback estava ativo e
dropando**: 22 linhas `[rotten-hearts] ... dropou ... para yang kai` no log (4 em 09/12
01:36–02:02Z e 18 em 11/12 05:14–06:11Z, exatamente durante a caçada reclamada).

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

### Fix (feito)

`rewardDoDia()` passou a usar `systemTime()` (ms) com `MS_PER_DAY = 86400000`, igual ao resto
do servidor. Um container por dia (00:00Z), como antes.

## 3. Divisão por área (divergência corrigida)

Antes: `entrega(TAINTED)` + `entrega(DARKLIGHT)` para qualquer um dos 22 nomes. Agora existe
`MONSTER_HEARTS[monstro] = { coração(es) }` e cada monstro rola só o coração da sua região
(tabela da §1.1); `Elder Bloodjaw` rola os dois.

## 4. Chance

`HEART_CHANCE = 1500` em escala 1..100000 → **1,5% por coração por kill**. Como agora cada
kill rola **1 coração** (região), a taxa caiu para **~1,5% por kill** (antes, rolando os dois,
era ~3%). Para manter os ~3% seria `HEART_CHANCE = 3000`.

Medição real (11/12, Darklight Core, rolando os DOIS): 18 corações entre 05:14:47Z e
06:11:44Z (57 min) ⇒ ~19 corações/h. Com a divisão por área, o esperado cai para ~9–10
corações/h de um tipo; com `HEART_CHANCE = 3000` volta a ~19/h do tipo certo.
**Decisão de mudar o `HEART_CHANCE` é do usuário** (hoje está 1500).

## 5. A pergunta do "buff": o que o kill dos bosses de blood dá

**Oficial** ([tibia.gg — Rotten Blood](https://tibia.gg/en/wiki/rotten-blood), §2): cada um
dos quatro bosses aplica **1 Bakragore's Taint**, sempre na mesma ordem
(Murcion → Vemiath → Chagorz → Ichgahal), independente de qual boss você matou:

| taint | efeito |
| --- | --- |
| 1º | criaturas melee podem trocar de posição com o player (o tile pisca 2 s antes) |
| 2º | criaturas que morrem podem renascer como Bloodjaws (mais HP/dano/XP, sem loot) |
| 3º | criaturas podem te imobilizar (root) e adicionam um 4º elemento de dano por área |
| 4º | você toma **+14% de dano de todas as fontes** |
| 5º (matar Bakragore) | fortalece os quatro efeitos anteriores |

**No servidor** existe **só o contador** em KV —
`data-otservbr-global/scripts/quests/rotten_blood_quest/creaturescripts_bosses_killed.lua:22-24`
(`kv:scoped("rotten-blood-quest"):set("taints", ...)`, teto 4) — usado para: (1) liberar a
entrada do Bakragore (`actions_entrances.lua:80-92`, exige `taints >= 4`); (2) condição dos
corações (`rotten_blood_hearts.lua`, `taints >= 1`). Nenhum dos efeitos de combate está
implementado (nada em `monster/quests/rotten_blood/*.lua` cita taint) e **não existe
ícone/condition** para o taint de sangue.

**O lado "soul" (Soul War) tem, e por isso "aparece"**:
- XP por taint: `+4,5% / +9,2% / +14,1% / +19,2% / +24,6%` —
  `data/events/scripts/player.lua:583-593` + `data-otservbr-global/lib/quests/soul_war.lua:26-32`;
- chance do Bag You Desire `+10%/taint` — `soul_war.lua:1117-1126` +
  `data/libs/functions/monstertype.lua:47-49`;
- ícone/condição visível `CONDITION_GOSHNARTAINT` (35) — `soul_war.lua:1192-1197`
  (`setTaintIcon`), `src/creatures/creatures_definitions.hpp:149`.

**Resposta curta**: o kill de boss de blood dá "só" o Bakragore's Taint (gate de entrada +
pré-requisito dos corações). O bônus visível que ele associa a "soul" é XP do Soul War por
taint + ícone do taint — e o Rotten Blood nunca teve isso implementado. Não é buff que "não
foi aplicado": não existe no datapack.

## 5.1 Aviso para o objetivo dele (manter taint para os corações)

- As taints **não expiram**. Quem tem relógio é o **cooldown de 20 h por boss**
  (`creaturescripts_bosses_killed.lua:11-13`), que limita ganhar taint nova do mesmo boss —
  a taint já ganha continua valendo. (Além do prazo de 68 h da quest para fechar os 4 —
  assunto do `rotten-blood-taint.md`.)
- **Matar o Bakragore zera as taints**: `creaturescripts_bosses_killed.lua:73-75`
  (`kv:set("taints", 0)`). Enquanto ele quiser manter `taint >= 1` para os corações caírem,
  **não vale matar o Bakragore**.

## 6. Entrega e resgate (mudou em 11/12)

**O coração agora cai na MOCHILA** (`ENTREGA = "backpack"`, padrão) — o cliente do usuário
não mostra/manuseia a janela de Reward (a "reward wall" do cliente é para o claim diário).
Se o backpack estiver cheio o item vai para o **Reward Container** (nunca é perdido).
Para voltar ao comportamento antigo: `ENTREGA = "reward"` (uma linha) + boot.

### Comandos de resgate (o problema maior: loot de boss preso)

O cliente não abre o reward chest, então **tudo** que cai em `player_rewards` (loot de boss
via `corpse:registerReward()`, corações, etc.) ficava preso. Foi criado
`data/scripts/talkactions/player/claim_reward.lua`:

| comando | o que faz |
| --- | --- |
| `!claimreward` / `!claimrewards` | move **tudo** do reward chest para a mochila |
| `!claimhearts` / `!claimheart` | move só `tainted heart` (43854) e `darklight heart` (43855) |
| `!claimreward <nome>` (god) | resgata o reward de outro jogador online |

Ordem por item: **mochila → depot (chest 1) → inbox**; o que não couber em nenhum **fica no
reward** e é reportado no chat. Se a mochila do `yang kai` estiver cheia o resgate vai para o
**depot** (ele precisa retirar no depot de qualquer cidade) — foi o caso: o resgate de 23
corações foi todo para o depot (ver §7).

### Bug de perda silenciosa no `Player:addItem` (achado e contornado)

`player:addItem(id, count, ...)` com `count > 1` **monta uma tabela** e, se um dos adds
falhar, ele retorna cedo com `return 1`: os itens restantes nunca são tentados e o item já
criado é destruído (o valor de retorno continua "verdadeiro" no Lua). Foi assim que **18
corações** sumiram (mochila cheia). O `claim_reward.lua` entrega **1 unidade por vez** e
remove a origem com `item:remove(entregues)` — nada é perdido. O drop do coração também usa
`count = 1` (seguro).

## 7. Validação e publicação

Provas de ponta a ponta (11/12):

- **Persistência em ms** (o bug da §2): após `/save`, `player_rewards` de 187 ganhou
  `sid 1364 → 43854 x11` e `sid 1365 → 43855 x7`, e essas linhas sobreviveram a vários
  restarts. Antes do fix: 22 drops e **0** linhas.
- **`!claimreward` funciona** (char de teste `Boss Hunter 4`): `/addreward tainted heart, 3` +
  `!claimreward` → `[claimreward] Boss Hunter 4 resgatou 3 item(ns) (3 no inventario)` e o DB
  mostrou `player_items` do player 5151 com `43854 x3`.
- **Alias + fix**: `!claimrewards yang kai` → `[claimreward] yang kai resgatou 18 item(ns)
  (18 no depot)`; DB depois do `/save`: `player_depotitems` de 187 com `43854 x11`,
  `43855 x8`.
- **Conta fechada**: 23 drops registrados no log ↔ 13× 43854 + 10× 43855 no char (2+2 na
  mochila, o resto no depot) — os 18 corações creditados via `/addreward` + os 5 que ele
  já tinha.
- Nenhum erro de Lua para os arquivos; sintaxe validada com `luac -p` em todos.

Publicação: commits no repo do servidor (`~/tibia-server/canary`), com `git add` explícito.
O `origin` é `opentibiabr/canary` (a conta não tem escrita); push no fork
`Shodocan/canary`, branch `custom/rotten-blood-hearts`.

## 8. O que o usuário tem de fazer (passo a passo)

1. **Corações presos (passado)**: já foram resgatados — mas caíram no **depot** (a mochila
   está cheia). Abra o **depot de qualquer cidade**, abra o depot chest e traga para a mochila
   os `tainted heart` / `darklight heart` (13 e 10 estão lá).
2. **Falar com o Altar** (5 tainted + 5 darklight + 50kk): ele usa `player:getItemCount()`, ou
   seja, os corações precisam estar **na mochila**, não no depot nem no reward.
3. **Daqui pra frente**: o coração de monstro de área cai **direto na mochila** e avisa no
   chat — o usuário não precisa fazer nada. Se a mochila estiver cheia, cai no Reward
   Container: aí rode `!claimrewards` (ou `!claimhearts` só para corações) **com espaço na
   mochila**.
4. **Loot de boss** (eldritch etc.) continua indo para o Reward Container (é o comportamento
   padrão do servidor): para pegar, rode `!claimreward`/`!claimrewards` com espaço na mochila
   (o que não couber vai para o depot).
5. **Objetivo "ter taint para os corações"**: as taints não expiram; não matar o Bakragore
   (§5.1). Como cada família de área só dá um tipo de coração, para juntar 5+5 ele precisa
   caçar nas DUAS famílias (§1.1: tainted em Jaded Roots/Putrefactory, darklight em Darklight
   Core/Gloom Pillars).

## 9. Cuidados de operação

- **Não usar `/reload scripts` nesta VM**: o reload recarrega items+monsters+NPCs, a VM tem
  `limits.memory = 4GiB` e o guest entrou em thrash (stall de 06:14Z a 06:27Z, 13 min de
  outage; o `SIGTERM` do reboot não salvou: `MySQL error [2002]`). Preferir
  `~/tibia-server/save-restart.sh --now` (save antes). Script e `items.xml` **exigem boot**.
- Libs de quest são uma **lista explícita** em `data-otservbr-global/lib/quests/quest.lua`
  (`dofile` por arquivo): um lib novo só carrega se for adicionado lá.
- `DEBUG = true` no script loga cada kill de monstro de área (`[rotten-debug]`, 2 linhas por
  kill). Desligar = `DEBUG = false` + boot.
