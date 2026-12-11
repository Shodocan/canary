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
| Bestiary + Charms | **pendente** (VM congelou no meio) | §3 | — |
| Market | **pendente** | §4 | — |
| Houses | **pendente** | §5 | — |
| Inbox / store inbox | **pendente** | §6 | — |
| Bug achado no caminho | `/inbox` (talkaction god) chamava `Player:addItemStoreInbox`, método que **não existia** no Lua | §6.1 | binding `Player.addItemStoreInbox` adicionado no binário |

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
3. **Duração/decay**: `dur=720000` gravada no item. O decay de imbuement
   agressivo só corre **fora de PZ e em fight mode** (`canDecayImbuement`); no
   templo (PZ) a duração não anda — comportamento oficial. Prova de decay com o
   char fora de PZ + monstro apanhando: *(pendente, ver §7)*.

---

## 3. Bestiary + Charms — pendente

Plano (ops já no payload): `best-add`/`best-info` (conta kill e charm point no
limiar), `charm-buy`/`charm-act` (action 0 desbloqueia, action 1 ativa),
`charm-spawn` + ataque pelo shim (proc do charm no log).
Persistência conferida: kills em `player_storage` chave `61305000+raceId`;
pontos/bits em `player_charms` (`charm_points`, `UnlockedRunesBit`,
`UsedRunesBit`).

---

## 4. Market — pendente

Plano (ops já no payload): `mk-depot` (item no depot locker, exigido para SELL),
`mk-create`, `mk-dump`, `mk-cancel`, `mk-accept`, `mk-expire`
(envelhece `created` e chama `Game.marketExpireOffers()`), `mk-open`, `mk-clear`.
Semântica verificada no código: oferta de venda vencida devolve o item para a
**inbox** do dono; oferta de compra vencida devolve o dinheiro para o **banco**
(`IOMarket::processExpiredOffers`). `counter = (id ^ 0xABCDEF) & 0xFFFF` e
`timestamp = created + MARKET_OFFER_DURATION` (2592000 s).

---

## 5. Houses — pendente

Plano (ops já no payload): `hs-list` (livres, preço/rent), `hs-owner`
(`House:setHouseOwner`), `hs-enter`/`hs-exit` (`player:getHouse`), `hs-item`
(item no tile + `house:getItems()`), `hs-rent` (`Game.payHouses`, saldo e
`houses.paid/warnings` antes/depois). Persistência: `houses.paid` no DB +
`saved` no boot.

---

## 6. Inbox / depot / store inbox — pendente

Plano (ops já no payload): `in-dump` (inbox e store inbox do alvo),
`in-offline` (entrega para player offline via `Game.getOfflinePlayer` +
`save`), `in-store` (`Player.addItemStoreInbox`), `in-take` (retirada).

### 6.1 Bug achado no caminho (corrigido no binário)

`/canary/data/scripts/talkactions/god/inbox_command.lua` chama
`target:addItemStoreInbox(...)`, mas **não havia binding Lua** para esse método
(só `Game::addItemStoreInbox` em C++ e `Player:getStoreInbox` em Lua). Qualquer
`/inbox Nome,add,id` morria com "attempt to call a nil value". Foi adicionado
`Player:addItemStoreInbox(itemId)` (chama `g_game().addItemStoreInbox`), que
conserta a talkaction sem tocar no datapack.

---

## 7. Pendências / próximo passo

1. **Decay** do imbuement com char fora de PZ em fight (medição de `dur` em t0 e
   t0+75 s).
2. Bestiary/Charms, Market, Houses, Inbox: rodar os ops do payload.
3. Confirmar `/inbox` da §6.1 num teste real (`/inbox Sys Tester,add,<item>`).
4. VM congelou (sshd sem banner) às ~10:30Z; retomar quando voltar e fazer
   **um único boot** combinado com `lootcontainer-srv-r1` (reinstalar binário
   dele) e `quests-audit-r1` (script de compatibilidade).
