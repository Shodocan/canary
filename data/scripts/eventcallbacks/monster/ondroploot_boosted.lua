--[[
	ondroploot_boosted.lua - loot do "boosted creature" (monstro aumentado do dia)
	Customizacao (servidor solo): itens, gemas do Wheel of Destiny (Gem Atelier) e
	dust da Exaltation Forge mais comuns no boosted creature.

	ANTES (original do datapack):
	  - 1 roll extra de loot com factor = 1.0 (mesma chance de um kill normal)
	  - nenhuma gema e nenhum dust de forge vinham do "boosted loot"

	DEPOIS (este arquivo):
	  - CONFIG.itemRolls rolls extras com CONFIG.itemFactor -> 3x chance por item por roll
	    (2 rolls x 3x = ~6x a contribuicao do boosted loot em relacao ao original)
	  - gemas: 1 roll por tier com chance nativa x CONFIG.gemChanceMultiplier
	    (nativo efetivo tambem e 1 roll/tier: o goto do gematelier corta os rolls
	    restantes). O boosted que nao e influenced/fiendish/archfoe tambem rola
	    gemas no tier "influenced", entao todo boosted da gema.
	  - dust: influenced/fiendish somam +1 roll nativo (2x o dust do kill); os
	    demais ganham random(3, 9) por kill, respeitando o limite do jogador.

	Numeros (antes/depois) documentados em RELATORIO-CUSTOM.md (secao "boosted loot").
	Ajuste fino: editar a tabela CONFIG abaixo e rodar /reload scripts (nao precisa
	de restart nem de /reload libs: tudo o que mudou esta neste arquivo).
]]

local CONFIG = {
	-- loot de itens: quantos rolls extras e qual o factor de cada roll
	-- (factor multiplica a chance de CADA item no roll; 3.0 = 3x)
	itemRolls = 2, -- antes: 1
	itemFactor = 3.0, -- antes: 1.0

	-- gemas do Wheel of Destiny (Gem Atelier)
	gemChanceMultiplier = 3, -- antes: 1 (nativo); chance = min(100000, nativa * 3)
	gemFallbackToInfluenced = true, -- boosted nao-classificado rola gemas como "influenced"

	-- dust da Exaltation Forge (moeda do jogador, nao item no corpse)
	dustFallbackMin = 3, -- boosted nao-classificado: dust como um influenced de stack 3
	dustFallbackMax = 9,
	dustClassifiedFactor = 3, -- influenced/fiendish: +1 roll nativo (random(stack, 3*stack)) = 2x o nativo
	dustSendMessage = true,

	-- diagnostico: true imprime no console do servidor o loot gerado de cada kill
	-- (usado na validacao; deixe false em producao)
	debugLog = false,
}

-- Espelho de data/libs/functions/gematelier.lua (chances base em 1/100000).
-- Se a tabela nativa mudar, atualize aqui tambem (nao alteramos o lib para o
-- reload ser apenas /reload scripts).
local GEM_TIERS = {
	lesser = {
		names = {
			"lesser guardian gem",
			"lesser marksman gem",
			"lesser sage gem",
			"lesser mystic gem",
			"lesser spiritualist gem",
		},
		chance = { influenced = 9000, fiendish = 3000, archfoe = 0 },
		rolls = 1,
	},
	regular = {
		names = {
			"guardian gem",
			"marksman gem",
			"sage gem",
			"mystic gem",
			"spiritualist gem",
		},
		chance = { influenced = 0, fiendish = 3000, archfoe = 9000 },
		rolls = 1,
	},
	greater = {
		names = {
			"greater guardian gem",
			"greater marksman gem",
			"greater sage gem",
			"greater mystic gem",
			"greater spiritualist gem",
		},
		chance = { influenced = 0, fiendish = 9000, archfoe = 3000 },
		rolls = 1,
	},
}

-- categoria de forge do monstro (mesma logica de gematelier.lua)
local function getGemCategory(monster)
	local mType = monster:getType()
	if not mType then
		return nil
	end
	local classification = monster:getMonsterForgeClassification()
	if classification == FORGE_INFLUENCED_MONSTER then
		return "influenced"
	elseif classification == FORGE_FIENDISH_MONSTER then
		return "fiendish"
	elseif (mType:bossRace() or ""):lower() == "archfoe" then
		return "archfoe"
	end
	return nil
end

local function mergeLoot(loot, itemId)
	loot[itemId] = loot[itemId] or { count = 0 }
	loot[itemId].count = loot[itemId].count + 1
end

-- Gemas do boosted: mesmas chances/tiers do Gem Atelier, com
-- gemChanceMultiplier aplicado e fallback para o tier "influenced".
local function generateBoostedGemLoot(monster)
	local category = getGemCategory(monster)
	if not category then
		if not CONFIG.gemFallbackToInfluenced then
			return {}
		end
		category = "influenced"
	end

	local loot = {}
	for _, tier in pairs(GEM_TIERS) do
		local chance = math.min(100000, (tier.chance[category] or 0) * CONFIG.gemChanceMultiplier)
		if chance > 0 then
			for _ = 1, tier.rolls do
				if math.random(1, 100000) <= chance then
					local itemType = ItemType(tier.names[math.random(1, #tier.names)])
					if itemType then
						mergeLoot(loot, itemType:getId())
					end
				end
			end
		end
	end
	return loot
end

-- Dust de forge: bonus por kill do boosted (respeita o limite do jogador).
--   influenced/fiendish: o ForgeMonster:onDeath ja concede random(stack, 3*stack);
--     aqui somamos um roll igual -> dust total do kill = 2x o nativo.
--   demais monstros: nao tem dust nativo -> concedemos random(3, 9) (equivale a
--     um influenced de stack 3), para o boosted sempre valer algo de forge.
local function grantBoostedDust(monster, player)
	local classification = monster:getMonsterForgeClassification()
	local stack = monster:getForgeStack() or 0
	local amount
	if classification ~= FORGE_NORMAL_MONSTER and stack > 0 then
		amount = math.random(stack, CONFIG.dustClassifiedFactor * stack)
	else
		amount = math.random(CONFIG.dustFallbackMin, CONFIG.dustFallbackMax)
	end
	if amount <= 0 then
		return 0
	end

	local total = player:getForgeDusts()
	local limit = player:getForgeDustLevel()
	if total >= limit then
		return 0
	end
	amount = math.min(amount, limit - total)
	player:addForgeDusts(amount)
	if CONFIG.dustSendMessage then
		player:sendTextMessage(MESSAGE_EVENT_ADVANCE, string.format(
			"Boosted loot: +%d dust for the Exaltation Forge (%d/%d).", amount, player:getForgeDusts(), limit))
	end
	return amount
end

local callback = EventCallback("MonsterOnDropLootBoosted")

function callback.monsterOnDropLoot(monster, corpse)
	if not monster or not corpse then
		return
	end
	if monster:getName():lower() ~= Game.getBoostedCreature():lower() then
		return
	end
	local mType = monster:getType()
	if not mType or mType:isRewardBoss() then
		return
	end
	local player = Player(corpse:getCorpseOwner())
	if not player or not player:canReceiveLoot() then
		return
	end

	-- 1) itens: rolls extras com factor (3x chance por item por roll)
	local lootTable = {}
	for _ = 1, CONFIG.itemRolls do
		lootTable = mType:generateLootRoll({ factor = CONFIG.itemFactor, gut = false }, lootTable, player)
	end
	corpse:addLoot(lootTable)

	-- 2) gemas do Wheel of Destiny (Gem Atelier)
	local gemLoot = generateBoostedGemLoot(monster)
	corpse:addLoot(gemLoot)

	-- 3) dust da Exaltation Forge
	local dust = grantBoostedDust(monster, player)

	-- 4) sufixo da mensagem de loot
	local msgSuffix = "boosted loot"
	if dust > 0 then
		msgSuffix = msgSuffix .. string.format(" + %d dust", dust)
	end
	local existingSuffix = corpse:getAttribute(ITEM_ATTRIBUTE_LOOTMESSAGE_SUFFIX) or ""
	if string.len(existingSuffix) > 0 then
		msgSuffix = existingSuffix .. ", " .. msgSuffix
	end
	corpse:setAttribute(ITEM_ATTRIBUTE_LOOTMESSAGE_SUFFIX, msgSuffix)

	if CONFIG.debugLog then
		local parts = {}
		for itemId, item in pairs(lootTable) do
			parts[#parts + 1] = string.format("%s(%d)x%d", ItemType(itemId):getName(), itemId, item.count)
		end
		local gemParts = {}
		for itemId, item in pairs(gemLoot) do
			gemParts[#gemParts + 1] = string.format("%s(%d)x%d", ItemType(itemId):getName(), itemId, item.count)
		end
		print(string.format("[boosted-loot] %s | itens: %s | gemas: %s | dust: %d | suffix: %s",
			monster:getName(), table.concat(parts, ", "), table.concat(gemParts, ", "), dust, msgSuffix))
	end
end

callback:register()

-- Hooks de teste/observacao (usados na validacao server-side; sem efeito no jogo)
BoostedLoot = {
	CONFIG = CONFIG,
	GEM_TIERS = GEM_TIERS,
	getGemCategory = getGemCategory,
	generateBoostedGemLoot = generateBoostedGemLoot,
	grantBoostedDust = grantBoostedDust,
}
