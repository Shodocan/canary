# Drift container × repo — `otbr-server-1` (11/12/2026)

Auditoria do que **roda no container** e **não está versionado no repo** `~/tibia-server/canary`
(VM `tibia-server-lan`). O `/canary` do container **não tem volume**: a única cópia do custom
vive na camada gravável do container e morre num `docker rm`.

- Container: `otbr-server-1`, imagem `ghcr.io/opentibiabr/canary:latest`
  (`sha256:860b9de9…`, criada em 2026-10-07T18:32Z, boot atual 2026-12-11T07:01:58Z).
- Repo: `~/tibia-server/canary`, base `5b28e24da` (= `fork/main` = `origin/main`, 10/12/2026) + 6 commits custom.
- Escopo comparado: `config.lua`, `data/**`, `data-otservbr-global/**`, `data-canary/**` (5.516 arquivos no repo).

## Sumário

| Classe | Qtd | Ação |
|---|---|---|
| (a) custom intencional só no container (ou só no working tree do repo) | **112** | versionado (commits `634af7482` + `fb4068a38`) |
| (b) divergência acidental / skew de versão (container congelado na imagem) | **24** | sem ação: repo já tem a versão do commit base |
| (c) backup/`.disabled` não carregado | **25** | sem ação: não é carregado pelo servidor (`data/**`) ou fica fora dele (`/canary` raiz) |

Dos 112 arquivos de (a): **46 novos** (só existiam no container)
e **66 alterados** (container com conteúdo que o repo não tinha).

**Versionado em:** branch `custom/server-drift` no repo da VM, publicada em
`fork` (`git@github.com:Shodocan/canary.git`) → `refs/heads/custom/server-drift` = `fb4068a38`.
`main` local foi fast-forwardada para o mesmo commit (o working tree de deploy passa a ter o custom).
O adendo no fim deste documento registra **+4 arquivos** que apareceram depois da varredura, copiados
no commit `58ba207df` — total versionado: **116** arquivos.

**Risco residual (leia):** o repo e o container continuam sendo **dois estados diferentes**.
Um deploy `repo → container` agora *não* derruba mais o custom, mas muda os 24 arquivos de (b)
(versão do commit base 10/12 por cima da versão da imagem 07/10) rodando sobre um binário C++ de 07/10.

## Método (reproduzível)

Três sinais independentes, para não confundir *custom* com *versão de imagem*:

1. **sha256 dos dois lados** (manifesto `find | sha256sum` no host/repo e via `docker exec` no container).
2. **mtime**: arquivo escrito no container tem mtime ≥ 2026-12-01; arquivo da imagem tem mtime
   `2026-10-07 18:02:25` (data de build). Isso separa “alguém escreveu isto no container” de “veio na imagem”.
3. **base git (`HEAD`)**: como o repo tem o commit base, dá para ver de que lado está a diferença
   (container-only, repo-only ou os dois).

```bash
# listas usadas (rodam na VM tibia-server-lan)
cd ~/tibia-server/canary
find data data-canary -type f -print0 | xargs -0 sha256sum > /tmp/man-repo.txt
find data-otservbr-global -type f ! -name '*.otbm' -print0 | xargs -0 sha256sum >> /tmp/man-repo.txt
docker exec otbr-server-1 sh -c 'cd /canary && find data data-canary -type f -print0 | xargs -0 sha256sum' > /tmp/man-cont.txt
docker exec otbr-server-1 sh -c 'cd /canary && find data data-otservbr-global -type f -newermt 2026-12-01' > /tmp/M.txt
# D = hash diferente; custom = D ∩ M; skew = D \ M (container não tocado = imagem)
```

## (a) Custom versionado

Tabela por tema. `container vs repo` = `+linhas/-linhas` (ou tamanho, se o arquivo só existia no container).

Commit `634af7482` = snapshot do WIP que já estava no *working tree do repo* e já deployado no
container (7 arquivos gamestore/taskboard + `solo_charm_points.lua`, `custom_cash71_harness.lua`,
`custom_huntingtask_reward.lua`). Commit `fb4068a38` = todo o resto, copiado do container.

> **Exceção de merge:** `data/modules/scripts/taskboard/rules.lua` e `settings.lua` tinham WIP
> **no repo** (revisão de 07-08/12, sem clampByte/u32) e uma revisão **mais nova no container**
> (08/12: `bountyPointsMultiplier`, `state.lua` com u32). O container venceu — o WIP do repo
> continua no histórico (commit `634af7482`) e o diff entre os dois commits é a evolução.

### Rates, loot e forja (risco alto)

| Arquivo | container vs repo | Risco se o arquivo sumir |
|---|---|---|
| `config.lua` | 688 linhas | ÚNICO arquivo de config do servidor e é gitignored no canary. Chaves custom: forgeMaxDust 10000, forgeBase/BonusSuccessRate, bestiaryKillMultiplier 100, autoLoot on, rateUseStages/rateHealthRegen/rateManaRegen, wheelPointsPerLevel 2, freePremium, removeCharges* false, staminaPz. Perder = servidor volta ao default (sem stage, dust cap 225). ATENÇÃO: start.sh reescreve no boot ip/mysql*/portas/serverName/dataPackDirectory (env CANARY_*), então essas chaves vêm do env, não do arquivo. |
| `data/XML/imbuements.xml` | +4/-3 | Duração de imbuement x10 (720000). Perder = imbuement de 20 h volta a 2 h. |
| `data/json/eventscheduler/events.json` | +20/-1 | Reverter = rate nativo. Ex.: dust da Forge 20x→1x, gemas do Wheel 20x→1x, loot raro x40/x20/x12→1x, exp por stage→rateExp do config. |
| `data/libs/functions/gematelier.lua` | +20/-1 | 20x gemas do Wheel (GEM_CHANCE_MULTIPLIER). Perder = gemas voltam a ~0,1/kill. |
| `data/libs/functions/monstertype.lua` | +15/-1 | Loot raro x40/x20/x12 por faixa de chance. Perder = loot raro volta ao nativo. |
| `data/libs/systems/exaltation_forge.lua` | +19/-2 | 20x dust da Forge (FORGE_DUST_MULTIPLIER). Perder = dust 20x menor (reportado pelo dust-rate-r1). |
| `data/scripts/actions/items/exercise_training_weapons.lua` | +3/-2 | Treino 5x mais rápido e cooldown do dummy 5x menor. Perder = treino lento. |
| `data/scripts/creaturescripts/player/regenerate_stamina.lua` | +3/-1 | Stamina offline x20 (1 ponto/9 s). Perder = volta a 1 ponto/3 min. |
| `data/scripts/eventcallbacks/monster/ondroploot_boosted.lua` | +191/-8 | Boosted creature com rolls extras de item/gema/dust. Perder = boosted volta a 1 roll plain. |
| `data/scripts/eventcallbacks/monster/ondroploot_soulring.lua` | 52 linhas | Reverter = rate nativo. Ex.: dust da Forge 20x→1x, gemas do Wheel 20x→1x, loot raro x40/x20/x12→1x, exp por stage→rateExp do config. |
| `data/scripts/eventcallbacks/player/forge_dust_nerf.lua` | 41 linhas | Reverter = rate nativo. Ex.: dust da Forge 20x→1x, gemas do Wheel 20x→1x, loot raro x40/x20/x12→1x, exp por stage→rateExp do config. |
| `data/stages.lua` | +19/-77 | Rates por level: 10x→200x exp, skill 1e6x, magic 1.5e6x. Perder = exp/skill/magic caem para rateExp/rateSkill do config (rateUseStages=true aponta para ele). |

### Buffs, consumíveis e QoL de spell

| Arquivo | container vs repo | Risco se o arquivo sumir |
|---|---|---|
| `data/scripts/actions/items/foods.lua` | +3/-1 | Comida infinita. Perder = comida passa a ser consumida. |
| `data/scripts/actions/items/potions.lua` | +6/-5 | Poções (berserk/mastermind/transcendence/bullseye/magic shield) x10 de duração. Perder = efeito volta a 10 min. |
| `data/scripts/actions/items/sweet_mangonaise_elixir.lua` | +3/-1 | Duração de buff x10, comida/elixir infinitos, familiar sem group cooldown. Reverter = buffs de 10 min voltam a 1 min e comida passa a ser consumida. |
| `data/scripts/spells/familiar/druid_familiar.lua` | +1/-1 | Duração de buff x10, comida/elixir infinitos, familiar sem group cooldown. Reverter = buffs de 10 min voltam a 1 min e comida passa a ser consumida. |
| `data/scripts/spells/familiar/knight_familiar.lua` | +1/-1 | Duração de buff x10, comida/elixir infinitos, familiar sem group cooldown. Reverter = buffs de 10 min voltam a 1 min e comida passa a ser consumida. |
| `data/scripts/spells/familiar/monk_familiar.lua` | +1/-1 | Duração de buff x10, comida/elixir infinitos, familiar sem group cooldown. Reverter = buffs de 10 min voltam a 1 min e comida passa a ser consumida. |
| `data/scripts/spells/familiar/paladin_familiar.lua` | +1/-1 | Duração de buff x10, comida/elixir infinitos, familiar sem group cooldown. Reverter = buffs de 10 min voltam a 1 min e comida passa a ser consumida. |
| `data/scripts/spells/familiar/sorcerer_familiar.lua` | +1/-1 | Duração de buff x10, comida/elixir infinitos, familiar sem group cooldown. Reverter = buffs de 10 min voltam a 1 min e comida passa a ser consumida. |
| `data/scripts/spells/healing/intense_recovery.lua` | +2/-1 | Duração de buff x10, comida/elixir infinitos, familiar sem group cooldown. Reverter = buffs de 10 min voltam a 1 min e comida passa a ser consumida. |
| `data/scripts/spells/healing/recovery.lua` | +2/-1 | Duração de buff x10, comida/elixir infinitos, familiar sem group cooldown. Reverter = buffs de 10 min voltam a 1 min e comida passa a ser consumida. |
| `data/scripts/spells/party/enchant_party.lua` | +2/-1 | Duração de buff x10, comida/elixir infinitos, familiar sem group cooldown. Reverter = buffs de 10 min voltam a 1 min e comida passa a ser consumida. |
| `data/scripts/spells/party/enlighten_party.lua` | +2/-1 | Duração de buff x10, comida/elixir infinitos, familiar sem group cooldown. Reverter = buffs de 10 min voltam a 1 min e comida passa a ser consumida. |
| `data/scripts/spells/party/heal_party.lua` | +2/-1 | Duração de buff x10, comida/elixir infinitos, familiar sem group cooldown. Reverter = buffs de 10 min voltam a 1 min e comida passa a ser consumida. |
| `data/scripts/spells/party/protect_party.lua` | +2/-1 | Duração de buff x10, comida/elixir infinitos, familiar sem group cooldown. Reverter = buffs de 10 min voltam a 1 min e comida passa a ser consumida. |
| `data/scripts/spells/party/train_party.lua` | +2/-1 | Duração de buff x10, comida/elixir infinitos, familiar sem group cooldown. Reverter = buffs de 10 min voltam a 1 min e comida passa a ser consumida. |
| `data/scripts/spells/support/blood_rage.lua` | +2/-1 | Duração de buff x10, comida/elixir infinitos, familiar sem group cooldown. Reverter = buffs de 10 min voltam a 1 min e comida passa a ser consumida. |
| `data/scripts/spells/support/charge.lua` | +3/-2 | Duração de buff x10, comida/elixir infinitos, familiar sem group cooldown. Reverter = buffs de 10 min voltam a 1 min e comida passa a ser consumida. |
| `data/scripts/spells/support/expose_weakness.lua` | +2/-1 | Duração de buff x10, comida/elixir infinitos, familiar sem group cooldown. Reverter = buffs de 10 min voltam a 1 min e comida passa a ser consumida. |
| `data/scripts/spells/support/great_light.lua` | +2/-1 | Duração de buff x10, comida/elixir infinitos, familiar sem group cooldown. Reverter = buffs de 10 min voltam a 1 min e comida passa a ser consumida. |
| `data/scripts/spells/support/haste.lua` | +3/-2 | Duração de buff x10, comida/elixir infinitos, familiar sem group cooldown. Reverter = buffs de 10 min voltam a 1 min e comida passa a ser consumida. |
| `data/scripts/spells/support/invisible.lua` | +2/-1 | Duração de buff x10, comida/elixir infinitos, familiar sem group cooldown. Reverter = buffs de 10 min voltam a 1 min e comida passa a ser consumida. |
| `data/scripts/spells/support/light.lua` | +2/-1 | Duração de buff x10, comida/elixir infinitos, familiar sem group cooldown. Reverter = buffs de 10 min voltam a 1 min e comida passa a ser consumida. |
| `data/scripts/spells/support/magic_shield.lua` | +2/-1 | Duração de buff x10, comida/elixir infinitos, familiar sem group cooldown. Reverter = buffs de 10 min voltam a 1 min e comida passa a ser consumida. |
| `data/scripts/spells/support/mentor_other.lua` | +2/-1 | Duração de buff x10, comida/elixir infinitos, familiar sem group cooldown. Reverter = buffs de 10 min voltam a 1 min e comida passa a ser consumida. |
| `data/scripts/spells/support/protector.lua` | +2/-1 | Duração de buff x10, comida/elixir infinitos, familiar sem group cooldown. Reverter = buffs de 10 min voltam a 1 min e comida passa a ser consumida. |
| `data/scripts/spells/support/sap_strength.lua` | +2/-1 | Duração de buff x10, comida/elixir infinitos, familiar sem group cooldown. Reverter = buffs de 10 min voltam a 1 min e comida passa a ser consumida. |
| `data/scripts/spells/support/sharpshooter.lua` | +2/-1 | Duração de buff x10, comida/elixir infinitos, familiar sem group cooldown. Reverter = buffs de 10 min voltam a 1 min e comida passa a ser consumida. |
| `data/scripts/spells/support/strong_haste.lua` | +3/-2 | Duração de buff x10, comida/elixir infinitos, familiar sem group cooldown. Reverter = buffs de 10 min voltam a 1 min e comida passa a ser consumida. |
| `data/scripts/spells/support/swift_foot.lua` | +4/-3 | Duração de buff x10, comida/elixir infinitos, familiar sem group cooldown. Reverter = buffs de 10 min voltam a 1 min e comida passa a ser consumida. |
| `data/scripts/spells/support/ultimate_light.lua` | +2/-1 | Duração de buff x10, comida/elixir infinitos, familiar sem group cooldown. Reverter = buffs de 10 min voltam a 1 min e comida passa a ser consumida. |

### Teleportes e checkers (solo)

| Arquivo | container vs repo | Risco se o arquivo sumir |
|---|---|---|
| `data-otservbr-global/scripts/actions/other/boss_check2.lua` | 445 linhas | Itens de teleporte (48179/48197/644/25718) e comandos !city/!hunt/!boss deixam de funcionar ou voltam com as restrições antigas caso o arquivo suma. |
| `data-otservbr-global/scripts/actions/other/boss_teleporter.lua` | 203 linhas | Itens de teleporte (48179/48197/644/25718) e comandos !city/!hunt/!boss deixam de funcionar ou voltam com as restrições antigas caso o arquivo suma. |
| `data-otservbr-global/scripts/actions/other/city_check.lua` | 116 linhas | Itens de teleporte (48179/48197/644/25718) e comandos !city/!hunt/!boss deixam de funcionar ou voltam com as restrições antigas caso o arquivo suma. |
| `data-otservbr-global/scripts/actions/other/city_teleporter.lua` | 155 linhas | Itens de teleporte (48179/48197/644/25718) e comandos !city/!hunt/!boss deixam de funcionar ou voltam com as restrições antigas caso o arquivo suma. |
| `data-otservbr-global/scripts/actions/other/hunt_check.lua` | 1059 linhas | Itens de teleporte (48179/48197/644/25718) e comandos !city/!hunt/!boss deixam de funcionar ou voltam com as restrições antigas caso o arquivo suma. |
| `data-otservbr-global/scripts/actions/other/hunt_teleporter.lua` | 290 linhas | Itens de teleporte (48179/48197/644/25718) e comandos !city/!hunt/!boss deixam de funcionar ou voltam com as restrições antigas caso o arquivo suma. |
| `data-otservbr-global/scripts/actions/other/temple_scroll.lua` | +11/-11 | Itens de teleporte (48179/48197/644/25718) e comandos !city/!hunt/!boss deixam de funcionar ou voltam com as restrições antigas caso o arquivo suma. |
| `data-otservbr-global/scripts/actions/other/tier_up_crystal.lua` | 237 linhas | Itens de teleporte (48179/48197/644/25718) e comandos !city/!hunt/!boss deixam de funcionar ou voltam com as restrições antigas caso o arquivo suma. |
| `data/scripts/talkactions/player/batch2_check.lua` | 140 linhas | Itens de teleporte (48179/48197/644/25718) e comandos !city/!hunt/!boss deixam de funcionar ou voltam com as restrições antigas caso o arquivo suma. |

### NPCs do servidor solo

| Arquivo | container vs repo | Risco se o arquivo sumir |
|---|---|---|
| `data-otservbr-global/npc/auctioneer.lua` | 228 linhas | NPC vende equipamento de quest/boss de grupo. Perder = NPC/estoque some. |
| `data-otservbr-global/npc/bloodshade_rotten.lua` | +57/-4 | NPC não existe mais no mundo (sem spawn) e o comando/!promote some; shop do NPC volta a não ter o item. |
| `data-otservbr-global/npc/gnomcruiter.lua` | 134 linhas | NPC não existe mais no mundo (sem spawn) e o comando/!promote some; shop do NPC volta a não ter o item. |
| `data-otservbr-global/npc/gnomfurry.lua` | +1/-0 | NPC não existe mais no mundo (sem spawn) e o comando/!promote some; shop do NPC volta a não ter o item. |
| `data-otservbr-global/npc/gnominer.lua` | +118/-2 | NPC não existe mais no mundo (sem spawn) e o comando/!promote some; shop do NPC volta a não ter o item. |
| `data-otservbr-global/npc/imbuement_broker.lua` | 209 linhas | NPC não existe mais no mundo (sem spawn) e o comando/!promote some; shop do NPC volta a não ter o item. |
| `data-otservbr-global/npc/nagging_naga.lua` | 98 linhas | NPC não existe mais no mundo (sem spawn) e o comando/!promote some; shop do NPC volta a não ter o item. |
| `data-otservbr-global/npc/pompan.lua` | +2/-0 | NPC não existe mais no mundo (sem spawn) e o comando/!promote some; shop do NPC volta a não ter o item. |
| `data-otservbr-global/npc/supply_broker.lua` | 169 linhas | NPC não existe mais no mundo (sem spawn) e o comando/!promote some; shop do NPC volta a não ter o item. |
| `data-otservbr-global/npc/teleport_broker.lua` | 135 linhas | Vende tier up crystal por 10000 forge dust. Perder = item inacessível. |
| `data-otservbr-global/scripts/globalevents/custom_npcs.lua` | 45 linhas | NPC não existe mais no mundo (sem spawn) e o comando/!promote some; shop do NPC volta a não ter o item. |
| `data-otservbr-global/scripts/talkactions/custom_commands.lua` | 133 linhas | NPC não existe mais no mundo (sem spawn) e o comando/!promote some; shop do NPC volta a não ter o item. |
| `data-otservbr-global/world/otservbr-npc.xml` | +12/-0 | NPC não existe mais no mundo (sem spawn) e o comando/!promote some; shop do NPC volta a não ter o item. |

### Game Store solo

| Arquivo | container vs repo | Risco se o arquivo sumir |
|---|---|---|
| `data/modules/scripts/gamestore/catalog/solo_charm_points.lua` | 39 linhas | Ofertas saem da loja. Reverter = catálogo nativo, sem as ofertas solo. |
| `data/modules/scripts/gamestore/catalog/solo_extras.lua` | 54 linhas | Ofertas saem da loja. Reverter = catálogo nativo, sem as ofertas solo. |
| `data/modules/scripts/gamestore/catalog/solo_imbuements.lua` | 1098 linhas | Ofertas saem da loja. Reverter = catálogo nativo, sem as ofertas solo. |
| `data/modules/scripts/gamestore/catalog/solo_supplies.lua` | 747 linhas | Ofertas saem da loja. Reverter = catálogo nativo, sem as ofertas solo. |

### Quests Rotten Blood / Primal Ordeal / Drume

| Arquivo | container vs repo | Risco se o arquivo sumir |
|---|---|---|
| `data-otservbr-global/lib/core/quests/catalog/031_tibia_tales.lua` | +2/-1 | Mecânica custom some: taints do Bakragore, hearts por área, questline do Primal Ordeal, sala só com o Drume. Chega a quebrar quest (storage/quest catalog não registrados). |
| `data-otservbr-global/lib/core/quests/catalog/052_primal_ordeal.lua` | 133 linhas | Mecânica custom some: taints do Bakragore, hearts por área, questline do Primal Ordeal, sala só com o Drume. Chega a quebrar quest (storage/quest catalog não registrados). |
| `data-otservbr-global/lib/core/quests/catalog/init.lua` | +1/-0 | Mecânica custom some: taints do Bakragore, hearts por área, questline do Primal Ordeal, sala só com o Drume. Chega a quebrar quest (storage/quest catalog não registrados). |
| `data-otservbr-global/lib/core/storages.lua` | +21/-0 | Storages novas do Primal Ordeal (missoes 47856-47879). Perder = quest comeca a se perder/duplicar. |
| `data-otservbr-global/lib/quests/quest.lua` | +6/-0 | dofile explicito de rotten_blood_taints.lua (garante o global). Perder = RottenBloodTaints nil e o log enche de erro. |
| `data-otservbr-global/monster/quests/ferumbras_ascension/bosses/ascending_ferumbras.lua` | +9/-9 | resistencias do boss zeradas no modo solo. Perder = boss volta a resistir a tudo. |
| `data-otservbr-global/monster/quests/rotten_blood/bloodjaw.lua` | 120 linhas | Mecânica custom some: taints do Bakragore, hearts por área, questline do Primal Ordeal, sala só com o Drume. Chega a quebrar quest (storage/quest catalog não registrados). |
| `data-otservbr-global/monster/quests/the_order_of_lion/bosses/drume.lua` | +8/-0 | Mecânica custom some: taints do Bakragore, hearts por área, questline do Primal Ordeal, sala só com o Drume. Chega a quebrar quest (storage/quest catalog não registrados). |
| `data-otservbr-global/scripts/lib/rotten_blood_taints.lua` | 240 linhas | Mecânica custom some: taints do Bakragore, hearts por área, questline do Primal Ordeal, sala só com o Drume. Chega a quebrar quest (storage/quest catalog não registrados). |
| `data-otservbr-global/scripts/quests/primal_ordeal_quest/primal_ordeal_questline.lua` | 758 linhas | Questline completa do Primal Ordeal (758 linhas). Perder = só as duas alavancas nativas. |
| `data-otservbr-global/scripts/quests/rotten_blood_quest/actions_entrances.lua` | +15/-5 | Mecânica custom some: taints do Bakragore, hearts por área, questline do Primal Ordeal, sala só com o Drume. Chega a quebrar quest (storage/quest catalog não registrados). |
| `data-otservbr-global/scripts/quests/rotten_blood_quest/creaturescripts_bosses_killed.lua` | +83/-8 | Mecânica custom some: taints do Bakragore, hearts por área, questline do Primal Ordeal, sala só com o Drume. Chega a quebrar quest (storage/quest catalog não registrados). |
| `data-otservbr-global/scripts/quests/the_order_of_lion/action-drume.lua` | +62/-16 | Mecânica custom some: taints do Bakragore, hearts por área, questline do Primal Ordeal, sala só com o Drume. Chega a quebrar quest (storage/quest catalog não registrados). |
| `data-otservbr-global/scripts/quests/the_primal_ordeal/creaturescripts_magma_bubble_death.lua` | +3/-0 | Mecânica custom some: taints do Bakragore, hearts por área, questline do Primal Ordeal, sala só com o Drume. Chega a quebrar quest (storage/quest catalog não registrados). |
| `data-otservbr-global/scripts/quests/the_primal_ordeal/creaturescripts_the_primal_menace_killed.lua` | +3/-0 | Mecânica custom some: taints do Bakragore, hearts por área, questline do Primal Ordeal, sala só com o Drume. Chega a quebrar quest (storage/quest catalog não registrados). |
| `data-otservbr-global/world/otservbr-monster.xml` | +1/-3 | Mecânica custom some: taints do Bakragore, hearts por área, questline do Primal Ordeal, sala só com o Drume. Chega a quebrar quest (storage/quest catalog não registrados). |
| `data/events/scripts/creature.lua` | +72/-0 | Efeitos 1/3/4 do Bakragore's Taint no onDrainHealth. Perder = taint sem swap/root/4o elemento/+14% dano. |
| `data/scripts/eventcallbacks/monster/rotten_blood_bloodjaw.lua` | 65 linhas | Mecânica custom some: taints do Bakragore, hearts por área, questline do Primal Ordeal, sala só com o Drume. Chega a quebrar quest (storage/quest catalog não registrados). |

### Task board x20 / bounty points

| Arquivo | container vs repo | Risco se o arquivo sumir |
|---|---|---|
| `data/modules/scripts/taskboard/rules.lua` | +11/-3 | Volta a reward/progresso nativo (kills e bounty points). O saldo de quem já acumulou fica inconsistente com o card. |
| `data/modules/scripts/taskboard/settings.lua` | +15/-5 | Volta a reward/progresso nativo (kills e bounty points). O saldo de quem já acumulou fica inconsistente com o card. |
| `data/modules/scripts/taskboard/state.lua` | +3/-3 | Volta a reward/progresso nativo (kills e bounty points). O saldo de quem já acumulou fica inconsistente com o card. |

### Spells 15.x que o datapack não tem

| Arquivo | container vs repo | Risco se o arquivo sumir |
|---|---|---|
| `data/scripts/spells/attack/death_echo.lua` | 70 linhas | Spell some do servidor (não é ensinada pelo auto-learn); o cliente continua tendo o ícone. |
| `data/scripts/spells/attack/divine_barrage.lua` | 41 linhas | Spell some do servidor (não é ensinada pelo auto-learn); o cliente continua tendo o ícone. |
| `data/scripts/spells/attack/ethereal_barrage.lua` | 44 linhas | Spell some do servidor (não é ensinada pelo auto-learn); o cliente continua tendo o ícone. |
| `data/scripts/spells/attack/forked_glacier.lua` | 40 linhas | Spell some do servidor (não é ensinada pelo auto-learn); o cliente continua tendo o ícone. |
| `data/scripts/spells/attack/forked_thorns.lua` | 40 linhas | Spell some do servidor (não é ensinada pelo auto-learn); o cliente continua tendo o ícone. |
| `data/scripts/spells/attack/shield_slam.lua` | 42 linhas | Spell some do servidor (não é ensinada pelo auto-learn); o cliente continua tendo o ícone. |
| `data/scripts/spells/attack/thousand_fist_blows.lua` | 45 linhas | Spell some do servidor (não é ensinada pelo auto-learn); o cliente continua tendo o ícone. |

### Solo: helpers, login, anel god, autoloot, bless, save

| Arquivo | container vs repo | Risco se o arquivo sumir |
|---|---|---|
| `data-otservbr-global/scripts/creaturescripts/others/custom_solo_login.lua` | 50 linhas | Auto-spells/quests no login, anel 'Soul of the Solo', !autoloot, !bless grátis, save no shutdown. Sem login.lua custom o auto-learn e os quests completos param. |
| `data-otservbr-global/scripts/lib/custom_solo_helpers.lua` | 557 linhas | Auto-spells/quests no login, anel 'Soul of the Solo', !autoloot, !bless grátis, save no shutdown. Sem login.lua custom o auto-learn e os quests completos param. |
| `data-otservbr-global/scripts/lib/custom_solo_spells.lua` | 545 linhas | Auto-spells/quests no login, anel 'Soul of the Solo', !autoloot, !bless grátis, save no shutdown. Sem login.lua custom o auto-learn e os quests completos param. |
| `data/scripts/creaturescripts/player/login.lua` | +3/-3 | pcall no kv do login (evita erro 500 no boot) + accountId correto. Perder = erro de login em conta sem kv. |
| `data/scripts/creaturescripts/player/offline_training.lua` | +1/-1 | offline training nativo desligado (usa o do custom). Perder = os dois sistemas ligados/save diferente. |
| `data/scripts/eventcallbacks/player/on_kill_taskboard.lua` | +8/-1 | Auto-spells/quests no login, anel 'Soul of the Solo', !autoloot, !bless grátis, save no shutdown. Sem login.lua custom o auto-learn e os quests completos param. |
| `data/scripts/globalevents/custom_batch2_soulring.lua` | 94 linhas | Auto-spells/quests no login, anel 'Soul of the Solo', !autoloot, !bless grátis, save no shutdown. Sem login.lua custom o auto-learn e os quests completos param. |
| `data/scripts/globalevents/custom_familiar_cooldown.lua` | 38 linhas | Auto-spells/quests no login, anel 'Soul of the Solo', !autoloot, !bless grátis, save no shutdown. Sem login.lua custom o auto-learn e os quests completos param. |
| `data/scripts/globalevents/custom_save_on_shutdown.lua` | 12 linhas | saveServer() no SIGTERM (docker restart). Perder = restart diário pode não salvar (o save-restart.sh cobre parcialmente). |
| `data/scripts/globalevents/custom_solo_goditem.lua` | 152 linhas | Auto-spells/quests no login, anel 'Soul of the Solo', !autoloot, !bless grátis, save no shutdown. Sem login.lua custom o auto-learn e os quests completos param. |
| `data/scripts/globalevents/custom_task20_harness.lua` | 40 linhas | Auto-spells/quests no login, anel 'Soul of the Solo', !autoloot, !bless grátis, save no shutdown. Sem login.lua custom o auto-learn e os quests completos param. |
| `data/scripts/talkactions/player/auto_loot.lua` | +30/-19 | !autoloot custom (toggle + KV). Perder = volta ao autoloot nativo. |
| `data/scripts/talkactions/player/bless.lua` | +21/-1 | !bless grátis (1..8). Perder = bless volta a custar dinheiro. |
| `data/scripts/talkactions/player/soul_god.lua` | 199 linhas | Auto-spells/quests no login, anel 'Soul of the Solo', !autoloot, !bless grátis, save no shutdown. Sem login.lua custom o auto-learn e os quests completos param. |

### Outros

| Arquivo | container vs repo | Risco se o arquivo sumir |
|---|---|---|
| `data/scripts/globalevents/custom_cash71_harness.lua` | 40 linhas | harness de validacao da Cash Shop 7.1 (roda 1x/s se o gatilho existir). |
| `data/scripts/globalevents/custom_huntingtask_reward.lua` | 108 linhas | recompensa da hunting task custom. |

### (b) Skew de versão — 24 arquivos (não versionados aqui)

O container tem a versão **da imagem (07/10)**; o repo tem a versão do **commit base (10/12)**.
Nenhum é custom: se perder o container, o repo já tem a versão dele. O risco é o inverso —
um deploy muda estes 24 arquivos. `linhas divergentes` = soma de +/- .

| Arquivo | linhas divergentes | O que muda (container → repo) |
|---|---|---|
| `data-otservbr-global/lib/quests/soul_war.lua` | 2 | — |
| `data-otservbr-global/monster/demons/true_dawnfire_asura.lua` | 2 | experiência 7475 → 8100 |
| `data-otservbr-global/monster/demons/true_midnight_asura.lua` | 2 | experiência 7313 → 8200 |
| `data-otservbr-global/monster/quests/soul_war/normal_monsters/monk's_apparition.lua` | 2 | raceId 1946 → 2636 |
| `data-otservbr-global/npc/mr_morris.lua` | 1 | storage 14899 |
| `data-otservbr-global/npc/ongulf.lua` | 2 | sorteio WyrdinKeyword 1..3 → 1..4 |
| `data-otservbr-global/npc/wyrdin.lua` | 3 | idem (keyword 4) |
| `data-otservbr-global/scripts/quests/soul_war/soul_war_mechanics.lua` | 2 | checagem de nome no atacante/criatura |
| `data-otservbr-global/scripts/systems/hazard_primal.lua` | 2 | posição do primal pod |
| `data/libs/functions/player.lua` | 6 | helpers de daily reward no Player |
| `data/libs/systems/daily_reward.lua` | 44 | reescrita do soul bonus |
| `data/libs/systems/encounters.lua` | 2 | typo `originaTick` |
| `data/modules/scripts/daily_reward/daily_reward.lua` | 197 | threshold 24h→25h, textos, API nova |
| `data/modules/scripts/gamestore/catalog/consumables_exercise_weapons.lua` | 2 | itemtype 50294 → 50293 |
| `data/modules/scripts/gamestore/catalog/consumables_kegs.lua` | 2 | `count` → `charges` 500 |
| `data/modules/scripts/gamestore/catalog/cosmetics_mounts.lua` | 12 | ids de mount |
| `data/modules/scripts/gamestore/catalog/cosmetics_outfits.lua` | 2 | ids de outfit |
| `data/modules/scripts/gamestore/catalog/house_decorations.lua` | 12 | itemtype 24416/24417 trocados |
| `data/modules/scripts/gamestore/catalog/house_furniture.lua` | 2 | itemtype 33043 → 33034 |
| `data/npclib/npc_system/npc_handler.lua` | 6 | guard `if npc then` no dialog |
| `data/scripts/globalevents/global_server_save.lua` | 4 | API do daily reward save |
| `data/scripts/spells/attack/lesser_ethereal_spear.lua` | 2 | spell:id 169 → 270 |
| `data/scripts/spells/attack/lesser_front_sweep.lua` | 2 | spell:id 168 → 271 |
| `data/scripts/talkactions/player/bank.lua` | 6 | validação de `amount` |

### (c) Backup / `.disabled` — 25 arquivos (não versionados)

Não são carregados: `src/lua/scripts/scripts.cpp:105-110` só aceita arquivo cuja extensão seja
exatamente `.lua` (`.disabled`, `.bak-*` ficam fora). São cópias/variantes manuais; o conteúdo
vivo equivalente já está versionado (ex.: `hunt_check.lua` ≡ `hunt_check.lua.disabled`).

**20 dentro das árvores `data*/`** (não carregados, cobertos pelo equivalente vivo):

| Arquivo | Tamanho |
|---|---|
| `data-otservbr-global/scripts/actions/other/boss_check.lua.disabled2` | 1100 linhas |
| `data-otservbr-global/scripts/actions/other/boss_check.lua.disabled3` | 880 linhas |
| `data-otservbr-global/scripts/actions/other/boss_check2.lua.bak-tp` | 418 linhas |
| `data-otservbr-global/scripts/actions/other/hunt_check.lua.disabled` | 980 linhas |
| `data-otservbr-global/scripts/actions/other/hunt_check.lua.disabled-1796499505` | 980 linhas |
| `data-otservbr-global/scripts/creaturescripts/others/custom_solo_login.lua.bak-1796486089` | 44 linhas |
| `data/items/items.xml.bak-rottenids-1796971478` | 85376 linhas |
| `data/modules/scripts/taskboard/rules.lua.bak-bountypts` | 1286 linhas |
| `data/modules/scripts/taskboard/settings.lua.bak-6000` | 558 linhas |
| `data/modules/scripts/taskboard/settings.lua.bak-bountypts` | 548 linhas |
| `data/modules/scripts/taskboard/state.lua.bak-bounty-u32-0713` | 532 linhas |
| `data/scripts/creaturescripts/player/login.lua.bak-1796500591` | 210 linhas |
| `data/scripts/creaturescripts/player/login.lua.bak-1796500605` | 210 linhas |
| `data/scripts/creaturescripts/player/login.lua.bak2-1796500787` | 210 linhas |
| `data/scripts/creaturescripts/player/offline_training.lua.bak-1796496966` | 83 linhas |
| `data/scripts/eventcallbacks/monster/rotten_blood_hearts.lua.bak-1796969652` | 96 linhas |
| `data/scripts/eventcallbacks/monster/rotten_blood_hearts.lua.bak-1796971475` | 114 linhas |
| `data/scripts/globalevents/custom_exercise_harness.lua.disabled2` | 167 linhas |
| `data/scripts/globalevents/custom_task11_harness.lua.disabled` | 59 linhas |
| `data/scripts/globalevents/custom_task11_harness.lua.disabled-1796499505` | 59 linhas |

**5 na raiz do `/canary`** (fora de qualquer árvore carregada; são backups manuais de `config.lua`/`items.xml`):

| Arquivo | Tamanho |
|---|---|
| `config.lua.bak-forge-1796505378` | 688 linhas |
| `config.lua.bak-save-1796499595` | 688 linhas |
| `config.lua.bak-save2-1796502465` | 688 linhas |
| `config.lua.bak-wheelpoints-20261211-065408` | 688 linhas |
| `items.xml.bak-crit-1796524527` | 85317 linhas |
## O que ficou de fora, e por quê

1. Itens (b) e (c) acima — justificados nas duas seções.
2. `/canary/backup-*` (≈70 diretórios), `core` (1,5 GB de core dump), `data/logs/*.log`, `cache/` —
   estado/artefato, não fonte. O que os `backup-*` guardam de relevante (ex.: `backup-stages-*/stages.lua`)
   já está coberto pelo commit.
3. Ambiente já publicado fora do Git e **fora do container** (não se perde com `docker rm`):
   o tar `otbr_server-data:/datapack-prestart-20261211-0615.tar.gz` (235 MB, 14.247 entradas de `/canary`).
   É o único backup fora do container, mas é do volume (some com `docker rm -v` / volume prune).

## Riscos que o commit reduz (exemplos)

| Se o container morresse hoje (antes do commit) | Efeito |
|---|---|
| `data/libs/systems/exaltation_forge.lua` | dust da Forge cai **20×** |
| `data/libs/functions/gematelier.lua` | gemas do Wheel caem **20×** |
| `data/stages.lua` | exp/skill/magic voltam ao rate do `config.lua` (10x→200x some) |
| `config.lua` | forgeMaxDust volta a 225, bestiary x100→x1, sem stage, sem autoLoot |
| `data/XML/imbuements.xml` | imbuement de 20 h volta a 2 h |
| `ondroploot_boosted.lua`, `monstertype.lua`, `gematelier.lua` | loot raro/boosted/gemas viram nativo |
| `primal_ordeal_questline.lua`, `rotten_blood_*` | questlines e mecânica de taint quebram (storage/quest catalog) |
| 42 arquivos novos | NPCs, teleporters e spells 15.x somem do servidor |

## Notas operacionais

- **`config.lua` é gitignored no canary** (`.gitignore`, seção `## CUSTOM`). Aqui foi versionado com
  `git add -f` na branch. O `start.sh` **reescreve** no boot: `ip`, `mysqlHost/User/Pass/Port/Database`,
  `serverName`, `loginProtocolPort`, `gameProtocolPort`, `legacy*GameProtocolPort`, `statusProtocolPort`,
  `statusTimeout`, `dataPackDirectory`, `mapDownloadUrl` — vindos das variáveis de ambiente `CANARY_*`
  do container (ex.: `CANARY_SERVER_IP=192.168.12.199`). Ou seja: essas chaves do arquivo são
  *stamped* a cada boot; as custom de verdade (forge, bestiary, stages, autoLoot) ficam.
- Referência adicional no repo `zerobot-linux` (versionada): `docs/reference/config.applied.lua` (cópia verbatim do
  que roda no container) e `docs/reference/stages.applied.lua` (já idêntico ao container). Ambos com sha256
  registrado no commit; este relatório também tem cópia em `canary:docs/reference/server-drift.md` (commit `cf3cde6d0`).
- Nenhum arquivo do container foi alterado nesta auditoria: só leitura de `/canary` + escrita no repo.
- Deploy continua sendo manual (docker cp por arquivo, evidência: mtime dos arquivos escritos no
  container = mtime do arquivo do repo). Não existe script de deploy no repo.

## Verificação

```bash
cd ~/tibia-server/canary
git log --oneline -3            # c1e135f35 → 634af7482 → fb4068a38
git branch --show-current        # main (== custom/server-drift após ff)
git ls-remote fork refs/heads/custom/server-drift   # = fb4068a38
# prova de paridade repo×container (deve sair igual):
for p in data/libs/systems/exaltation_forge.lua data/libs/functions/gematelier.lua config.lua data/stages.lua; do
  echo "$p $(sha256sum "$p" | cut -c1-16) $(docker exec otbr-server-1 sha256sum /canary/$p | cut -c1-16)"; done
```

Resultado esperado: os dois lados saem com o **mesmo sha256**. Hashes registrados (11/12/2026, repo == container):

| Arquivo | sha256 |
|---|---|
| `config.lua` (== `zerobot-linux/docs/reference/config.applied.lua`) | `cf87b30147201f9f433320779790f85f5b53ca0aff7c5850156d6154e87982c7` |
| `data/stages.lua` (== `zerobot-linux/docs/reference/stages.applied.lua`) | `d35edc444f8e21f1cae6a0861c106dedc63e0cf4df83505b56c7d8df499c88cc` |
| `data/libs/systems/exaltation_forge.lua` | `5042aae4e70d66d7fa3f5e9e252196e80150c51b8bf60cacdb39ea5fc4aa9fba` |
| `data/libs/functions/gematelier.lua` | `e05ea82613196733b69ab203d594d8678a5b37d3e290281e321ffeef2429c606` |
| `data/libs/functions/monstertype.lua` | `4de520df9859f877517694f8d1597646c73fbd0829fb7d5a22081d35c9db7183` |

Obs.: no momento do fecho desta auditoria outro agente estava editando
`data-otservbr-global/world/otservbr-monster.xml` **no repo** (+35 linhas de spawn were/bulltaur, WIP
dele, não commitado por mim).

## Adendo — delta depois do fecho da varredura (11/12, ~07:40-07:45)

Entre a varredura e o fecho, outro(s) agente(s) escreveram no container e reiniciaram o
servidor (`StartedAt 2026-12-11T07:40:54Z`). Nova varredura sha256 dos dois lados achou
**4 arquivos com conteúdo novo só no container** (repo ainda no snapshot anterior).
Copiados para o repo no commit `58ba207df` (mesma branch), 11/12/2026 07:41 UTC:

| Arquivo | Conteúdo novo que estava só no container |
|---|---|
| `data-otservbr-global/scripts/lib/rotten_blood_taints.lua` | salas dos bosses (Murcion, Vemiath, Chagorz, Ichgahal, Bakragore) e o hub dos levers entram na lista de áreas |
| `data/scripts/eventcallbacks/monster/rotten_blood_bloodjaw.lua` | `logger.info` com `spawn #` do Bloodjaw |
| `data-otservbr-global/scripts/actions/other/hunt_check.lua` | comando `!mtype <nome>` (checagem direta de nome de monstro) |
| `data-otservbr-global/npc/teleport_broker.lua` | linha-comentário `-- MUTACAO DE TESTE DO RESTORE` (marcador de teste; candidato a limpeza) |

Fora do escopo (WIP de outro agente, **não** commitado por mim, mas verificado):
`data-otservbr-global/world/otservbr-monster.xml` (+35 linhas de spawn were/bulltaur; repo == container)
e, no `zerobot-linux`, `docs/reference/hunts/hunt_check.lua` + `hunts-safe.txt`.

Lição operacional: o container é escrito por vários agentes em paralelo; uma varredura é um
retrato de instante. Antes de um deploy, repetir a varredura da seção *Verificação*.
