# Rotten Blood / Bakragore's Taint — auditoria contra a fonte oficial e correção

Auditoria + correção em 11/12/2026 (agente `taint-mechanic-r1`).

Alvo: Canary na VM (`ssh tibia-server-lan`), container `otbr-server-1`, datapack
`/canary/data-otservbr-global`. **O `/canary` do host local é cópia stock**; o real é o da
VM. Não há bind mount do datapack: as edições vivem DENTRO do container (o volume
`otbr_server-data` só carrega `/data`), então o repo em `/home/wdcas/tibia-server/canary` é
sincronizado a partir do container antes do commit.

## 1. Fonte oficial

| Fonte | O que confirma |
|---|---|
| <https://tibia.gg/en/wiki/rotten-blood> (espelho TibiaWiki/TibiaGG, CC BY-SA) | As 5 maldicoes na ordem fixa: 1a troca de posicao, 2a Bloodjaw, 3a root + 4o elemento, 4a **+14% de dano recebido**, 5a (Bakragore) amplifica as quatro. 4o elemento por area: Jaded Roots Death, Darklight Core Fire, Gloom Pillars Energy, Putrefactory Earth. "A Bloodshade can clear your taints (`manage`) once every 68 hours". Cooldown de 20 h **por boss** e ordem sugerida Murcion -> Vemiath -> Chagorz -> Ichgahal. Bloodjaw: "more HP/damage, XP, no loot". |
| <https://tibia.gg/en/wiki/bloodjaw> | Bloodjaw: 40 000 HP, 24 000 XP, melee + Root + Fear + Life Drain, nas 4 areas; a pagina nao lista loot. |
| <https://www.tibiaqa.com/33839> (resposta selecionada) | "After 68 hours of getting a taint, players are able to reset them by talking to A Bloodshade"; o 5o taint e a **final**, dada ao derrotar o Bakragore, que **amplifica** as quatro; derrotar o Bakragore **zera as normais**; a ordem e' fixa independente do boss. |

**Numeros confirmados:** 5 maldicoes (4 normais + a final) e **68 h** para liberar a
limpeza pelo NPC A Bloodshade.

### Interpretacao que resolveu o ponto ambiguo das 68 h

As 68 h **nao sao "a taint reseta sozinha depois de 68 h"**: o reset e' um ATO do NPC
A Bloodshade (palavra `manage`), liberado quando ja' passaram 68 h desde a primeira
maldicao do ciclo. Isso **nao conflita** com o cooldown de 20 h por boss do
`canFightBoss`/`BossLever`: sao coisas diferentes e coexistem —

* 20 h por boss = reabrir o *lever* daquele boss (confirmado na propria fonte);
* 68 h = janela para o NPC limpar as maldicoes (e tambem o `timeToFightAgain` do lever
  do Bakragore, que ja' existia em `actions_bakragore_lever.lua`).

## 2. Auditoria item a item

| # | Mecanica oficial | Antes | Onde (antes) |
|---|---|---|---|
| 1 | 5 maldicoes; a 5a (final) vem do Bakragore e persiste | **DIVERGENTE** — so' existiam as 4 normais com teto `math.min(..., 4)`; a final nao existia; textos `N/4` | `creaturescripts_bosses_killed.lua:23`, `:84` |
| 2 | 4 areas, entrada de cada boss | OK | `actions_entrances.lua:1-19` |
| 3 | Janela de 68 h + limpeza pelo NPC A Bloodshade | **FALTANDO** — o NPC so' dava o `access`; nenhuma chave de tempo nem dialogo | `npc/bloodshade_rotten.lua` |
| 4 | Efeito 1 — melee troca de posicao, aviso de 2 s | **FALTANDO** | — |
| 5 | Efeito 2 — criatura morta pode virar Bloodjaw, >= 2 taints | **FALTANDO** — `Elder Bloodjaw` existia (86 k HP, 0 XP, invocado pelo Bakragore); o **Bloodjaw** (40 k HP / 24 k XP) nao existia e nada nascia na morte | `monster/quests/rotten_blood/elder_bloodjaw.lua` |
| 6 | Efeito 3 — root + 4o elemento da area, >= 3 taints | **FALTANDO** | — |
| 7 | Efeito 4 — +14% de dano recebido com 4 taints | **FALTANDO** | — |
| 8 | Efeito 5 (Bakragore) amplifica os quatro | **FALTANDO** (aproximado: chances sobem com total = 5) | — |
| 9 | Bakragore zera as normais e concede a 5a (final, persistente) | **DIVERGENTE** — zerava para 0 e nunca concedia a final | `creaturescripts_bosses_killed.lua:74` |
| 10 | Cooldown de 20 h por boss | OK (e' oficial) | `creaturescripts_bosses_killed.lua:13` |
| 11 | Cooldown de 68 h do Bakragore | OK | `actions_bakragore_lever.lua` (`timeToFightAgain = ParseDuration("68h")`) |
| 12 | Altar: 5 tainted + 5 darklight + 50 kk -> Bag You Covet | OK | `npc/altar.lua:59-73` |
| 13 | Coracao nao e' loot de corpo (vem do Reward Container) | OK | `data/scripts/eventcallbacks/monster/rotten_blood_hearts.lua` |
| 14 | Ordem fixa, independente de qual boss morre | OK | `creaturescripts_bosses_killed.lua` (qualquer um dos 4 da +1) |
| 15 | Penalty de wipe no Bakragore (apaga as 2 ultimas taints e o progresso de 2 bosses aleatorios) | **FALTANDO** | — |

## 3. O que foi implementado

Estado no KV `rotten-blood-quest` (lib `data-otservbr-global/scripts/lib/rotten_blood_taints.lua`):

* `taints` 0..4 — maldicoes **normais**, uma por boss derrotado, respeitando a janela de
  20 h daquele boss. Sao elas que abrem a entrada do Bakragore;
* `finalTaint` 0/1 — a 5a maldicao, concedida ao derrotar o Bakragore, **persistente**;
* `firstTaint` — carimbo da 1a maldicao do ciclo, base da janela de 68 h;
* `total = taints + finalTaint`, exibido como `N/5`. O contador **nao trava em 4**: o 4o
  filho mostra `4/5`, a entrada do Bakragore abre com as 4 normais, e o ciclo
  pos-Bakragore vai de `1/5` (so' a final) a `5/5`.

Areas: retangulos tirados do proprio `otservbr.otbm` (flood-fill 3D a partir das 4
posicoes de entrada) + as `specPos` dos 5 levers de boss + o hub. Sao disjuntos (o hub vem
por ultimo, porque contem as salas), o que permite identificar a area e escolher o 4o
elemento certo.

| Arquivo | Mudanca |
|---|---|
| `data-otservbr-global/scripts/lib/rotten_blood_taints.lua` | **novo** — estado, areas, janela de 68 h, efeito 1 (troca de posicao), constantes dos efeitos |
| `data-otservbr-global/lib/quests/quest.lua` | `dofile` do helper (redundancia: ele ja' carrega por `scripts/lib`, que e' `isLib=true`) |
| `.../scripts/quests/rotten_blood_quest/creaturescripts_bosses_killed.lua` | teto 5, 5a maldicao pelo Bakragore, `firstTaint`, textos `N/5` |
| `.../scripts/quests/rotten_blood_quest/actions_entrances.lua` | contador `N/5`; a entrada continua exigindo as 4 normais |
| `.../npc/bloodshade_rotten.lua` | `manage`/`taint` + `yes` (limpa as normais) / `all` (limpa tudo), so' depois das 68 h |
| `.../monster/quests/rotten_blood/bloodjaw.lua` | **novo** — Bloodjaw 40 k HP / 24 k XP, armor 124, root + fear + life drain |
| `data/scripts/eventcallbacks/monster/rotten_blood_bloodjaw.lua` | **novo** — na morte de criatura na area, com >= 2 taints, chance de nascer um Bloodjaw |
| `data/events/scripts/creature.lua` | `Creature:onDrainHealth` — efeito 1 (com o lib), +14% com >= 4 taints e root/4o elemento com >= 3 |

### Por que `Creature:onDrainHealth`

E' o **unico** ponto capaz de ALTERAR o dano que chega no jogador: `src/game/game.cpp`
chama `eventCreatureOnDrainHealth(target, attacker, ...)` para todo mundo e usa os valores
de volta. O EventCallback `creatureOnDrainHealth` e' `(void)` e serve so' para observar.

### Cuidado que ja' custou um boot: onde colocar arquivos novos

`data-otservbr-global/lib/**` **nao** e' carregado automaticamente — `lib/lib.lua` usa
`dofile` de uma LISTA e `lib/quests/quest.lua` e' essa lista. Ja'
`data-otservbr-global/scripts/lib/**` e' carregado por `loadScripts(dir, isLib=true)`
(`src/lua/scripts/scripts.cpp:154` faz `loadFile` de cada `.lua`) **antes** de `scripts/`.
Por isso o helper mora em `scripts/lib/`. O `dofile` no `quest.lua` e' redundancia barata
(o arquivo tem guarda `if RottenBloodTaints then return end`).

### Limitacoes / aproximacoes assumidas

* **4o elemento** nao e' um ataque separado: entra como dano **secundario** do mesmo golpe,
  com o tipo elemental da area (40% do golpe). Se o golpe ja' tinha secundario, o valor e'
  somado e o tipo do secundario original e' mantido.
* **5a maldicao (amplificacao)** e' aproximada: as chances de root/elemento/Bloodjaw sobem
  quando `total = 5`, em vez de um sistema de amplificacao por efeito.
* **Sem loot**: o Bloodjaw usa o corpse `43669` ("a dead elder bloodjaw"), porque nao existe
  item `dead bloodjaw` no `items.xml` — assim nao e' preciso mexer no cliente.
* **Troca de posicao**: usa efeito `CONST_ME_MAGIC_BLUE` nos dois SQM como aviso e executa
  a troca 2 s depois, so' se ninguem saiu do tile. O efeito exato do cliente oficial nao
  foi reproduzido.
* **Wipe penalty** (item 15) segue faltando.
* As chances (`ROOT_CHANCE`, `ELEMENT_CHANCE`, `ELEMENT_RATIO`, `BLOODJAW_CHANCE`,
  `SWAP_CHANCE`) sao calibráveis na lib; a wiki nao publica os numeros.
* `RottenBloodTaints.DEBUG = true` deixa log em cada aplicacao (~3 linhas/s numa cacada
  pesada). Desligar depois nao exige mais boot? Sim, exige (nao ha `/reload` funcional).

## 4. Prova in-game (11/12/2026)

Char de prova: **`Taint`**, conta **`@agenttaint`**, criada por SQL com `accounts.type = 6`
(libera os talkactions GM via `TalkActions::checkWord:67`, que curto-circuita para
`ACCOUNT_TYPE_GOD`) e `players.group_id = 1` (char normal, **atacavel por monstro** —
necessario para medir o +14%). Slot 70 / display :370.

### a) Ganho real de maldicao por morte de boss (caminho de codigo de verdade)

```
[rotten-taint] murcion killed by Taint: taints 0 -> 1 (regular=1, final=0)
```

Como o boss foi morto: `/m Murcion` + um golpe do char (para entrar no damage map) e
`/attr health,-999999`. **`/attr` sozinho NAO da taint** — `addHealth` nao atribui dano a
jogador e `onDeathForDamagingPlayers` nao encontra ninguem; o char precisa acertar o boss
ao menos uma vez.

### b) Contador `N/5` na entrada do Bakragore (mensagem real do servidor)

Com 3 normais + a final (total 4) e as 4 janelas abertas:

```
You have 4/5 taints - all four regular taints are needed.
```

Com 4 normais + a final (total 5) a entrada **abre** e o char foi teleportado para
`33071,32403,15` (sala do lever do Bakragore) — confirmado pelo leitor de posicao.

### c) Contador 1 -> 4 e a 5a (final)

`/setkv` + `/getkv` (resposta real do servidor, na ordem):

```
KV: [rotten-blood-quest.taints] = 1 set for Taint  | kv[...taints] for Taint: 1
KV: [rotten-blood-quest.taints] = 2 set for Taint  | kv[...taints] for Taint: 2
KV: [rotten-blood-quest.taints] = 3 set for Taint  | kv[...taints] for Taint: 3
KV: [rotten-blood-quest.taints] = 4 set for Taint  | kv[...taints] for Taint: 4
KV: [rotten-blood-quest.finalTaint] = 1 set for Taint | kv[...finalTaint] for Taint: 1
```

### d) Efeito 4 — +14% de dano recebido

Medido no char **do usuario** (yang kai, Gloom Pillars, taints = 4) durante a cacada dele,
sem eu encostar: o log traz o valor bruto e o final, e `final == ceil(bruto * 1.14)`
exatamente.

```
[rotten-taint] +14% dano em yang kai em Gloom Pillars: bruto=499 final=569 (taints=4)   # 568.86
[rotten-taint] +14% dano em yang kai em Gloom Pillars: bruto=697 final=795 (taints=4)   # 794.58
[rotten-taint] +14% dano em yang kai em Gloom Pillars: bruto=161 final=184 (taints=4)   # 183.54
[rotten-taint] +14% dano em yang kai em Gloom Pillars: bruto=8   final=10  (taints=4)   #  9.12
```

### e) Efeito 2 — Bloodjaw nascendo

No meu char (Taint, Jaded Roots, 2 taints), matando `Cave Rat`:

```
[rotten-taint] Bloodjaw nasceu em 33843 31651 ...   (char do usuario em Gloom Pillars:
[rotten-taint] Bloodjaw nasceu em 33892 31911 ...   4 nascimentos em 07:03:15-48)
```

Confirmado tambem pelo leitor de criaturas: `{"name": "Bloodjaw", "distance": 1}` adjacente
ao char.

### f) Efeito 3 — root e 4o elemento por area

```
[rotten-taint] root em yang kai (Gloom Pillars)
[rotten-taint] 4o elemento Gloom Pillars em yang kai (+200 dano)
```

Em ~20 s de log: 59 aplicacoes de +14%, 13 de 4o elemento, 11 de root.

### g) Efeito 1 — troca de posicao

```
[rotten-taint] troca de posicao em Gloom Pillars: jogador 33903,31908 <-> criatura 33904,31909
```

### h) Boot limpo

Depois do fix, o boot nao registrou nenhum `Lua Script Error`. O bug encontrado no
primeiro boot (27 erros) foi `attempt to index global 'RottenBloodTaints' (a nil value)`
— o helper estava em `lib/quests/`, que nao e' carregado (ver §3).

## 5. Backup e rollback

Estado anterior dentro do container: `/canary/backup-taint-r1-20261211-035450/` (mesmos
caminhos relativos). Rollback = copiar de volta e restartar (nao ha `/reload` confiavel
neste servidor: `Game.reload` derruba o container).

## 6. Como ajustar sem codigo

Todos os numeros sao constantes na lib. Para provar/ajustar em jogo:
`/getkv rotten-blood-quest.taints`, `/setkv rotten-blood-quest.taints,<n>`,
`/setkv rotten-blood-quest.finalTaint,<0|1>`, `/setkv rotten-blood-quest.<boss>.cooldown,<epoch>`
(o `0` libera a janela de 20 h daquele boss) e `/clearcooldown <boss>` para o cooldown do
lever. O NPC A Bloodshade responde a `manage`/`taint` e `yes`/`all` depois das 68 h.
