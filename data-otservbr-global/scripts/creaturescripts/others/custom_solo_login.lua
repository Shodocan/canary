-- Customizacao task-9 (servidor solo): auto-spells + quests/acessos completos
if not CustomSolo then
	dofile(DATA_DIRECTORY .. "/scripts/lib/custom_solo_helpers.lua")
end

local customSoloLogin = CreatureEvent("CustomSoloLogin")

function customSoloLogin.onLogin(player)
	-- spells da vocacao (lista gerada do datapack: tools/gen-spells.py)
	local spells, learnedNames, baseVocation = CustomSolo.learnAllSpells(player)
	local storages = CustomSolo.completeQuests(player)

	if spells > 0 then
		logger.info("[custom-solo] {}: {} spell(s) aprendida(s) [vocacao {} / lista {} spells]: {}",
			player:getName(), spells, tostring(baseVocation),
			tostring(CustomSoloSpellCounts and CustomSoloSpellCounts[baseVocation] or "?"),
			table.concat(learnedNames, ", "))
	end
	if storages > 0 then
		logger.info("[custom-solo] {}: {} storage(s) de quest/acesso ajustado(s).", player:getName(), storages)
	end

	-- Log das rates efetivas (stages) para validacao/evidencia
	local expRate = getRateFromTable(experienceStages, player:getLevel(), configManager.getNumber(configKeys.RATE_EXPERIENCE))
	local magicLevel = player:getMagicLevel()
	local magicRate = getRateFromTable(magicLevelStages, magicLevel, configManager.getNumber(configKeys.RATE_MAGIC))
	local swordRate = getRateFromTable(skillsStages, player:getSkillLevel(SKILL_SWORD), configManager.getNumber(configKeys.RATE_SKILL))
	-- loot efetivo = rateLoot do config (int) x evento do EventsScheduler (percent) / 100
	local lootBase = configManager.getNumber(configKeys.RATE_LOOT)
	local lootSchedule = tonumber(SCHEDULE_LOOT_RATE) or 100
	local lootEffective = (lootBase * lootSchedule) / 100
	local hpRegen = configManager.getFloat(configKeys.RATE_HEALTH_REGEN)
	local manaRegen = configManager.getFloat(configKeys.RATE_MANA_REGEN)
	local manaGain = player:getVocation():getManaGainAmount()
	logger.info("[custom-solo] {} level {} ml {} -> exp {}x | skill(sword) {}x | magic {}x | loot {}x (config {} x evento {}%) | regen hp {}x mana {}x (mana/tick {})",
		player:getName(), player:getLevel(), magicLevel, expRate, swordRate, magicRate, lootEffective, lootBase, lootSchedule, hpRegen, manaRegen, manaGain)

	-- Potions infinitas: evita acumular frascos vazios a cada gole (flask desativado)
	-- player:kv():set("talkaction.potions.flask", true)

	player:sendTextMessage(MESSAGE_EVENT_ADVANCE,
		"Servidor customizado: spells da vocacao aprendidas, quests e acessos liberados.")
	player:sendTextMessage(MESSAGE_EVENT_ADVANCE,
		"Comandos: !serverinfo (rates) | !bless | !promote | !temple | !quests | !spells | !boss | !autoloot (liga/desliga)")
	player:sendTextMessage(MESSAGE_EVENT_ADVANCE,
		"NPCs na frente do temple de Thais: Imbuement Broker (imbuiments/gold token), Supply Broker (runas/potions/exercise), Auctioneer (itens de grupo/quest).")
	return true
end

customSoloLogin:register()
