--[[
	CUSTOM (task-11): boost de 20x no drop das gemas do Wheel of Destiny.

	Sistema nativo (Gem Atelier): Monster:generateGemAtelierLoot() rola, por
	categoria do monstro, uma chance em 1/100000 para cada tier:
	    categoria   lesser  regular  greater
	    influenced   9000        0        0
	    fiendish     3000     3000     9000
	    archfoe         0     9000     3000
	(archfoe = bosses com bossRace "Archfoe"; maxCount = 2/2/1 rolagens)

	Aqui a chance de cada tier e multiplicada por GEM_CHANCE_MULTIPLIER (20x),
	com teto de 100000 (100%). Efeito medido no kill real (ver relatorio):
	  influenced  0,098 -> 2,000 gemas/kill  (20,4x)
	  fiendish    0,150 -> 2,920 gemas/kill  (19,4x)
	  archfoe     0,131 -> 2,600 gemas/kill  (19,9x)
	A estrutura de raridade por tier e a mesma do nativo (so escalada).
]]
local GEM_CHANCE_MULTIPLIER = 20

-- espelho global para diagnostico/validacao (harness server-side)
GEM_ATELIER_BOOST = { chanceMultiplier = GEM_CHANCE_MULTIPLIER }

local config = {
	lesser = {
		names = {
			"lesser guardian gem",
			"lesser marksman gem",
			"lesser sage gem",
			"lesser mystic gem",
			"lesser spiritualist gem",
		},
		chance = {
			influenced = 9000,
			fiendish = 3000,
			archfoe = 0,
		},
		maxCount = 2,
	},
	regular = {
		names = {
			"guardian gem",
			"marksman gem",
			"sage gem",
			"mystic gem",
			"spiritualist gem",
		},
		chance = {
			influenced = 0,
			fiendish = 3000,
			archfoe = 9000,
		},
		maxCount = 2,
	},
	greater = {
		names = {
			"greater guardian gem",
			"greater marksman gem",
			"greater sage gem",
			"greater mystic gem",
			"greater spiritualist gem",
		},
		chance = {
			influenced = 0,
			fiendish = 9000,
			archfoe = 3000,
		},
		maxCount = 1,
	},
}

function Monster:generateGemAtelierLoot()
	local mType = self:getType()
	if not mType then
		return {}
	end
	local category = "none"
	local forgeClassification = self:getMonsterForgeClassification()
	if forgeClassification == FORGE_INFLUENCED_MONSTER then
		category = "influenced"
	elseif forgeClassification == FORGE_FIENDISH_MONSTER then
		category = "fiendish"
	elseif (mType:bossRace() or ""):lower() == "archfoe" then
		category = "archfoe"
	end
	if category == "none" then
		return {}
	end

	local loot = {}
	for _, gemConfig in pairs(config) do
		local chance = math.min(100000, (gemConfig.chance[category] or 0) * GEM_CHANCE_MULTIPLIER)
		local names = gemConfig.names
		local maxCount = gemConfig.maxCount
		if chance > 0 then
			for i = 1, maxCount do
				local roll = math.random(1, 100000)
				if roll > chance then
					goto continue
				end

				local name = names[math.random(1, #names)]
				local itemType = ItemType(name)
				if not itemType then
					goto continue
				end
				if loot[itemType:getId()] then
					loot[itemType:getId()].count = loot[itemType:getId()].count + 1
				else
					loot[itemType:getId()] = { count = 1 }
				end
			end
		end
		::continue::
	end
	return loot
end
