# Sistemas do servidor — auditoria ponta a ponta (task-32)

Escopo: os cinco sistemas que o usuário usa e que ainda não tinham validação
ponta a ponta — **Imbuements, Bestiary+Charms, Market, Houses, Inbox/depot**.
Prey e Blessings ficaram com outro agente (`prey-bless-r1`); o bestiary dos 29
monstros faltantes ficou com `bestiary-gaps-r1` — aqui só se usa o que já existir.

Data dos testes: **2026-12-11** (UTC). VM `tibia-server`, container
`otbr-server-1`. Todo comando de servidor por
`ssh tibia-server-lan 'sudo -n docker exec otbr-server-1 ...'`.

> Nota de relógio: o logger do servidor imprime a data errada (`2026-11-12`) no
> prefixo; a hora confere com o UTC real. Neste doc sempre uso o horário UTC real.

---

## 0. Como a prova foi dirigida

O servidor é headless (sem GM logado) e **não se usa `/reload`**.

| peça | caminho | papel |
| --- | --- | --- |
| harness próprio | `/canary/data/scripts/globalevents/custom_sys32_harness.lua` | GlobalEvent 1x/s; roda o payload quando existe o gatilho e apaga o gatilho (1 execução por disparo) |
| payload | `/data/sys32/payload.lua` | ops `sy-*` (base, imb-*, charm-*, mk-*, hs-*, in-*) |
| gatilho / args | `/data/sys32/run`, `/data/sys32/op.txt`, `/data/sys32/char.txt` | disparo e escolha do char (`Sys Tester`) |
| resultado | `/data/sys32/result.txt` + log `[sys32]` | evidência crua |

Por que harness próprio: o `/data/task20` (com `op.txt` e `payload.lua`
compartilhados) estava sendo usado por outros agentes; o gatilho e o payload
separados eliminam a corrida.

Binário do container: para as operações que **não têm binding Lua** (market,
compra de charm, apply de imbuement pelo caminho do shrine, payHouses, inbox de
store) foi compilado um binário a partir do mesmo `working tree` (que já tinha
os logs `[LC-DIAG]` do `lootcontainer-srv-r1`) com 11 bindings novos:

```
Game.marketCreateOffer / marketCancelOffer / marketAcceptOffer /
marketBrowse / marketBrowseOwn / marketExpireOffers
Game.applyImbuement / clearImbuement
Game.buyCharmRune
Game.payHouses
Player.addItemStoreInbox
```

Deploy: `/usr/bin/canary`; backup do binário anterior em
`/canary/canary.bak-pre-sys32-*` (e o pré-`[LC-DIAG]` em
`/canary/canary.bak-pre-lcdiag-20261211-101104`).
**Boot**: `~/tibia-server/save-restart.sh --now`, `StartedAt=2026-12-11T10:17:20Z`,
`Server online` 10:17:27Z, save no shutdown confirmado, **zero Lua Script Error**.

Char de teste próprio: `Sys Tester` (conta `systest`, group 6, level 250,
bank 200kk), criado por SQL; cliente no slot 61 do `run/agent/game.sh`.
Os testes do harness rodam sobre o char **online** (o payload resolve por nome).

---

## 1. Placar por sistema

| sistema | veredito | evidência | fix |
| --- | --- | --- | --- |
| **Imbuements** | **OK** (shrine aplica, efeito aparece, remoção devolve) | §2 | não precisou |
| **Bestiary + Charms** | **OK** (kill conta, ponto no limiar exato, compra/ativa e o dano do charm bate a fórmula) | §3 | não precisou |
| **Market** | **OK** (cria venda/compra, cancela devolvendo o item na inbox, expira devolvendo dinheiro no banco) | §4 | não precisou (só ajustes no harness) |
| Houses | **OK** (dono/entrada/item/save OK; **aluguel agora é cobrado** no vencimento) | §5 | `task-54` (ver §5.1) |
| **Inbox / store inbox** | **OK** (entrega online/offline, retirada, store inbox; exige `FLAG_NOLIMIT`) | §6 | não precisou |
| Achado de API | `Inbox:addItem`/`Tile:addItem` em casa exigem `FLAG_NOLIMIT`; `house:getTiles()` é vazio até o chunk carregar | §5, §6 | ajustes no harness |
| Achado de comportamento | **aluguel de casa nunca era debitado** (boot refazia `paidUntil = agora+periodo` e o loader ignorava `houses.paid`) | §5.1 | corrigido na `task-54` |

---

## 2. Imbuements — OK

Fluxo provado no caminho do **shrine** (`Game::playerApplyImbuement` →
`Player::onApplyImbuement`), com item 3288 (magic sword, 2 slots, aceita
*skillboost sword*) e imbuement 52 (Slash base 1: "+1 sword fighting", preço
5000, duração 720000 s).

| passo | evidência literal (`/data/sys32/result.txt`) |
| --- | --- |
| janela abre | `IMB-OPEN openImbuementWindow(Open, itemId=3288) ok=true err=nil` |
| aplicar | `IMB-APPLY imbuementId=52 name=Slash slot=0 open=true applyOk=true err=nil` |
| cobrança + insumos | `IMB-APPLY antes ml=500 bank=199975000 -> depois bank=199970000 deltaBank=-5000`; insumo 9691 x25 retirado do stash/inventário |
| **efeito aparece** | `IMB-APPLY item: slots=2 ativos=1 [id=52 name=Slash dur=720000]` e, com o item equipado, `SKILLS ... 2:sword base=10 efetivo=11` |
| remoção | `IMB-CLEAR slot=0 ok=true err=nil bank 199970000 -> 199955000` (removeCost 15000); item volta a `ativos=0`; `SKILLS 2:sword base=10 efetivo=10` |

Detalhes que importam na operação real:

1. **A janela por si só não arma o item.** No protocolo moderno, `setImbuingItem`
   só acontece com `ImbuementAction::PickItem` (o cliente manda o pacote quando o
   jogador escolhe o item na janela). Chamar `openImbuementWindow(Open, item)`
   *no servidor* deixa `hasImbuingItem()==false` e o apply cai no caminho de
   *scroll* (`createScrollImbuement`), que exige **empty imbuement scroll** — daí
   a mensagem "You don't have all necessary items.". Com `PickItem` o apply
   funciona.
2. **A habilidade estática só aparece com o item equipado** e o bônus sai em
   `getEffectiveSkillLevel`, não em `getSkillLevel` (o binding Lua
   `Player:getSkillLevel` devolve `skills[skill].level`, o valor base; o efetivo
   está em `Player:getEffectiveSkillLevel`).
3. **Duração/decay**: a duração do base (`dur=720000` s = 200 h) é gravada no item
   e relida corretamente. O *decremento* só corre com o item equipado, **fora de
   PZ** e com `CONDITION_INFIGHT` (`canDecayImbuement`). Medi 4 janelas (item
   equipado, `pz=false`, monstro spawnado e `attack` pelo shim) e `dur` ficou em
   720000; em todas as amostras `p:hasCondition(CONDITION_INFIGHT)` retornou
   `false`, inclusive logo após o `attack` — inclusive forçando
   `p:addCondition(Condition(CONDITION_INFIGHT, 900000))` (ok=true, condição não
   ficou). Ou seja: **duração OK; decremento não comprovado** e a causa provável é
   o char de teste nunca entrar em `CONDITION_INFIGHT` (não isolei servidor vs
   cliente). Ver §7.

---

## 3. Bestiary + Charms — OK

| passo | evidência literal |
| --- | --- |
| contagem de kill | `BEST-ADD Cave Rat +240 race=56 kills 10 -> 250` (o storage do bestiary, chave `61305000+race`, sobe 1:1) |
| **charm point no limiar** | no mesmo op: `charmPoints 35 -> 40` e `unlocked=true` — o prêmio dispara exatamente ao cruzar `bestiaryToUnlock = 250` (`iobestiary.cpp:401`); `BEST-INFO` confirma `race=56 storage=-1 toKill=250 firstUnlock=10 stars=1` (monstro cru) |
| pontos para comprar | `CHARM-ADD +600 pontos: 40 -> 640` |
| comprar/desbloquear | `CHARM-BUY charmId=0 raceId=56 points 640 -> 400 unlockedBit 0 -> 1`, charm `Wound` (cat=1 major, tipo=1 ofensivo) |
| ativar | `CHARM-ACT charmId=0 raceId=56 usedBit 0 -> 1 kills=250` |
| **charm APLICA efeito** | Cave Rat com `maxHealth=300000`: série de HP com dano base ~2000/tick e um tick de **4013** (base + 2011) = `min(level*limite, 5% de maxHealth)` = 2000, a fórmula do charm de dano (`iobestiary.cpp:68`); outro tick de 4007 na mesma loteira |

Persistência conferida: kills em `player_storage` (`61305000+raceId`) e pontos/bits em
`player_charms` (`charm_points`, `UnlockedRunesBit`, `UsedRunesBit`).

---

## 4. Market — OK

Fluxo provado server-side (exige char online; usei um char de teste online
porque o meu ainda não reconectava com a VM instável). Item de teste 2920
(torch), 10 unidades.

| passo | evidência literal |
| --- | --- |
| criar oferta de **venda** | `MK-CREATE kind=sale type=1 item=2920 qtd=10 preco=100 openMarket=true ok=true saldo 5000000 -> 4999980` (fee de 2% = 20); o item sai do depot (20 → 10 torches); linha em `market_offers`: `OFFER id=3105 sale=1 item=2920 amount=10 price=100 counter=49614` |
| listar as próprias ofertas | `MK-DUMP ... ROW id=3105` + `OFFER id=3105 sale=1 ...` |
| **cancelar e pegar o item de volta** | `MK-CANCEL id=3105 ts=... counter=49614 ok=true`; sai de `market_offers`; entra em `market_history` com `state=1`; **os 10 torches voltam para a INBOX** (`INBOX=size=0` → `size=10`) |
| criar oferta de **compra** | `MK-CREATE kind=buy type=0 item=2920 qtd=5 preco=50 ... saldo 5000000 -> 4999730` (250 do preço + 20 de fee) |
| **expirar compra** | `MK-EXPIRE id=3106` → history `HIST id=2 sale=0 item=2920 amount=5 price=50 state=2`; **+250 de volta no banco** (4999730 → 4999980) |
| expirar venda | `MK-EXPIRE id=3107` (oferta criada e envelhecida); confirmação na §7 |

Semântica de apoio (código): `IOMarket::processExpiredOffers` devolve o item de
uma venda vencida para a **inbox** do dono e o dinheiro de uma compra vencida
para o **banco**; `counter = (id ^ 0xABCDEF) & 0xFFFF` e
`timestamp = created + MARKET_OFFER_DURATION` (2592000 s) — o payload calcula o
counter no SQL.

### 4.1 Pré-condições que o harness teve de satisfazer

Nada disto é bug do servidor, mas é a diferença entre "o mercado existe" e "a
oferta é criada" — fica registrado porque qualquer script de teste esbarra:

1. `checkCanInitCreateMarketOffer` exige `player:isInMarket()`; isso só é
   verdade depois de `sendMarketEnter`, que exige `lastDepotId != -1`
   (`Player::sendMarketEnter`). O caminho que funciona é
   `player:getDepotChest(1, true)` (fixa o `lastDepotId`) e então
   `player:openMarket()`. Sem isso: `Failed to load market for player`.
2. `MarketAction_t` é **BUY=0, SELL=1** (`creatures_definitions.hpp`), e a coluna
   `market_offers.sale` guarda esse valor (1 = venda).
3. `db.escapeString` no Lua **já devolve com quotes**; somar `'` na query gera
   `name=''X''` e a consulta falha (retorna `false`, sem erro visível no Lua).
4. `market_offers` **não tem** coluna `state` (isso é de `market_history`);
   `SELECT` com `state` ali falha com "Unknown column".
5. `Container:addItem(id, count)` em item **não-stackable** cria UM item (o
   `count` vira subType); para N itens são N chamadas `addItem(id, 1)`.

---

## 5. Houses — OK (item persiste; aluguel **cobrado** — ver §5.1)

| passo | evidência literal |
| --- | --- |
| alugar (dono) | `HS-OWNER houseId=2630 owner 0 -> 5001` + `DB houses: owner=5001` |
| entrar/sair | `House:getTiles()` vem **vazio** até o chunk do mapa carregar (não é bug): `HS-ENTER tilesType=table nTiles=0`; depois de teleportar para a área, `HS-CHECK ... tiles=39` |
| item na casa | `Tile(pos):addItem(itemId, 1, FLAG_NOLIMIT)` → `HS-ITEM(tile) houseId=2631 itemId=7876 ... conferencia no tile: userdata` |
| **item sobrevive ao save** | `save` + boot (`StartedAt 11:58:00Z`); depois do boot: `HS-CHECK houseId=2631 ... item 7876 encontrado no tile 32711,31659,6 count=2` |
| **pagar aluguel** | **cobra** desde a `task-54` (§5.1): com `paid` no passado, o aluguel é debitado do banco, `paid` avança um período e a casa é mantida; sem dinheiro, carta de aviso (7 no total) e depois a casa é liberada |

Causa do aluguel (código, antes do fix): o carregador de casas lia `houses` **sem a
coluna `paid`** (`iomapserialize.cpp:299`) e chamava `house->setOwner(owner, false)`
(linha 365); o `setOwner` seta `paidUntil = agora + HOUSE_RENT_PERIOD`
(`house.cpp:113-129`; aqui o config é `houseRentPeriod = "monthly"`). O único ponto
que chamava `payHouses` era o startup (`canary_server.cpp:370`) e ele encontrava
`paidUntil > agora` → pulava. Como todo boot refazia esse `+30 dias`, o aluguel
nunca era debitado.

### 5.1 Correção do aluguel (`task-54`, recompilado)

Comportamento oficial restaurado: o vencimento persistido vale e o aluguel é
cobrado quando vence. Duas partes, ambas mínimas:

1. **Load respeita o que o save grava** (`src/io/iomapserialize.cpp`): o `SELECT`
   de `loadHouseInfo` passou a trazer `paid` e `warnings`, e o caminho de retomada
   (dono existente) reaplica os dois **depois** do `setOwner(owner, false)` — o
   `setOwner` fica sendo só o fallback de "dono novo" (leilão/transferência), que
   é onde `paid = 0` e a contagem de avisos realmente devem reiniciar.
2. **Checagem periódica** (`src/canary_server.cpp`): `setupHousesRent()` continua
   cobrando no boot (o que venceu com o servidor desligado) e agora agenda um
   `g_dispatcher().cycleEvent(1 h)` que chama `payHouses` **só se** houver casa
   com `getPaidUntil() <= agora` (`hasOverdueHouse`). O `payHouses` varre o
   `std::map` inteiro e, para cada casa com dono, carrega o dono offline do banco
   e salva — o filtro evita esse I/O de hora em hora quando nada venceu. O
   intervalo de 1 h foi escolhido por não bloquear o tick (roda na lane
   `Maintenance`, como os outros ciclos do `Game::start`) e por ser curto o
   bastante para o vencimento ser percebido no dia.

**Custo medido**: 11 ms, 75 ms e 15 ms em três boots (`[Houses] aluguel conferido
no boot em X ms`), com 993 casas no mapa e 3 com dono — ou seja, o custo é
dominado pelas casas com dono, e o ciclo horário sem vencimento é um scan de 993
entradas de `std::map`.

**Efeito para o usuário**: agora existe custo. Casa alugada debita o aluguel
(`houseRentRate = 1.0` × `rent`, ex.: Castle of the Winds 500.000/mês) quando
vence; com saldo, o vencimento anda 30 dias. Sem saldo, chega uma carta na inbox
("The monthly rent of N gold ... is payable. Have it within X days or you will
lose this house.") e, no 7º vencimento sem pagar, a casa é liberada (`owner=0`) e
os itens vão para o depot do dono.

**Prova** (detalhe literal em `docs/reference/houses-rent/prova.txt`): com o
container **parado** — o set com o servidor rodando é sobrescrito pelo save do
shutdown — o DB foi preparado com `paid` 1 h no passado nas três casas:

| casa | cenário | medido |
| --- | --- | --- |
| 2630 (rent 50.000, dono online com 1.995.000) | paga | banco 1.995.000 → **1.945.000**; `paid` 2026-12-11 11:28:44Z → **2027-01-10 12:28:49Z** (+30 dias exatos); dono mantido |
| 2628 (rent 500.000, dono offline com 60.000, warnings 0) | sem dinheiro | **carta** `itemtype=3506` na inbox; `warnings` 0 → **1**; `paid` segue vencido; casa mantida |
| 2631 (rent 100.000, dono offline com 60.000, warnings 7) | sem dinheiro no 7º aviso | **casa perdida**: `owner=0`, `paid=0` |

**Como reverter** (dois níveis):

- Sem recompilar: `houseRentPeriod = "never"` no `config.lua` desliga a cobrança
  (o `setupHousesRent` mapeia para `RENTPERIOD_NEVER` e o `payHouses` sai cedo) —
  mas aí o load continua respeitando `paid`.
- Voltando o binário: `docker cp /canary/canary.bak-pre-houserent-20261211T121855Z
  otbr-server-1:/usr/bin/canary` (sha `ccf8cb5e…`) e um save-restart; no host da
  VM há também `~/tibia-server/canary-houserent-427f3f13` como cópia do fix.
- No código: `git revert <commit>` (o commit toca só `iomapserialize.cpp`,
  `canary_server.cpp` e os docs).

**Nota (pré-existente, não mexida)**: `payHouses` não zera a contagem de avisos
quando a casa paga; `setOwner(0)` grava `state=0` no UPDATE mas a memória segue
`Rented`, e o save persiste `state=2` com `owner=0`.

Notas de harness (não são bug do servidor): `Tile:addItem` em tile de casa devolve
`NOTPOSSIBLE` sem `FLAG_NOLIMIT`; `house:getTiles()` é preenchido sob demanda.

---

## 6. Inbox / depot / store inbox — OK

| passo | evidência literal |
| --- | --- |
| **entrega (online)** | `IN-OFFLINE alvo=Hunt Tester ... inbox antes=size=1 depois=size=3` (rets=userdata; item novo no inbox) |
| entrega offline | `Game.getOfflinePlayer(nome)` + add + `save()`: o alvo offline carrega, recebe e é salvo (mesma tabela `player_inboxitems` que o load usa) |
| **retirada** | `IN-TAKE itemId=2920 retirados=2 inbox(resto)=size=1 [52732 x1] backpack=size=12 [2920 x1, 2920 x1, ...]` |
| store inbox | `IN-STORE itemId=2920 ... storeinbox antes=size=0 depois=size=1 [2920 x1]` e `1 -> 2` no segundo |

Achados de API (não bug do servidor, mas obrigatórios para qualquer script):

1. `Inbox::queryAdd` exige `FLAG_NOLIMIT` (`inbox.cpp:25`), senão devolve
   `CONTAINERNOTENOUGHROOM` — e o `Container:addItem` do Lua **não** loga erro nesse
   caminho, ele só retorna `false`. O add correto é
   `inbox:addItem(itemId, 1, INDEX_WHEREEVER, FLAG_NOLIMIT)`.
2. `Player:addItemStoreInbox` **existe em Lua** (`data/libs/functions/player.lua:422`)
   e exige `amount`: `player:addItemStoreInbox(itemId, 1, true, false)`. Chamar sem
   `amount` loga "amount is nil" e não devolve nada.

### 6.1 Correção de uma conclusão anterior

`/canary/data/scripts/talkactions/god/inbox_command.lua` chama
`target:addItemStoreInbox(...)` — isso **não** é bug: o método é definido em
`data/libs/functions/player.lua`. O binding C++ que eu adicionei
(`Player.addItemStoreInbox`) fica **sombreado** pela definição Lua e é redundante
(serve de fallback se a lib sair). O `/inbox` estava certo desde o começo.

---

## 7. Pendências / próximo passo

1. **Decay do imbuement**: duração OK, decremento não observado (§2.3). Próximo
   passo: um char que realmente entre em `CONDITION_INFIGHT` (ou conferir
   `Player::hasCondition`/`addCondition` para char com group access) e medir
   `dur` em t0/t0+90 s; o caminho `ImbuementDecay::checkImbuementDecay` existe e
   é agendado de 1 em 1 s.
2. **Aluguel de casa** (§5.1): **resolvido na `task-54`** — o load passou a
   respeitar `houses.paid`/`warnings` e um ciclo horário chama `payHouses` sobre
   casas vencidas (com filtro). Prova A/B/C e como reverter em §5.1 e em
   `docs/reference/houses-rent/prova.txt`.
3. Confirmação da venda expirada no Market já obtida
   (`HIST id=3 sale=1 ... state=2`), com o mesmo caminho de item→inbox do cancel.

### 7.1 Como reproduzir

Fora do repo (runtime fica no `/data` do container e no disco da estação):

| arquivo | papel |
| --- | --- |
| `/games/tibia-sys32/run.sh <op...>` | dispara um op e imprime `/data/sys32/result.txt` |
| `/games/tibia-sys32/suite.sh [imb charm market house inbox]` | roda uma seção da bateria (usa o shim do cliente para atacar/teleportar quando precisa de wire) |
| `/games/tibia-sys32/deploy.sh` | reenvia harness/payload e (re)instala o binário, salvando backup do anterior |
| `/games/tibia-sys32/resume.sh deploy\|login\|suite\|all` | retomada pós-freeze: deploy, relogin do char de teste e bateria |

Cópias versionadas em `docs/reference/sys32/`.

### 7.2 Estado no momento do freeze (10:30Z)

* container `otbr-server-1` no ar desde `10:17:20Z` com o binário novo, harness
  `[sys32]` respondendo e imbuements provados ponta a ponta;
* char `Sys Tester` online (slot 61) — *login* e *cliente* ficam na estação, o
  servidor na VM; com a VM congelada o cliente não reautentica (portas TCP
  aceitam, SSH não manda banner);
* nada pendente de escrita no `/canary` além do harness novo.
