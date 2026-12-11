-- Customizacao task-9 (servidor solo): vende todas as runas, potions e exercise weapons (estoque infinito)
local internalNpcName = "Supply Broker"
local npcType = Game.createNpcType(internalNpcName)
local npcConfig = {}

npcConfig.name = internalNpcName
npcConfig.description = internalNpcName

npcConfig.health = 100
npcConfig.maxHealth = npcConfig.health
npcConfig.walkInterval = 2000
npcConfig.walkRadius = 2

npcConfig.outfit = {
	lookType = 130,
	lookHead = 38,
	lookBody = 83,
	lookLegs = 92,
	lookFeet = 95,
	lookAddons = 0,
}

npcConfig.flags = {
	floorchange = false,
	profession = "trader",
}
npcConfig.speechBubble = SPEECHBUBBLE_TRADE

npcConfig.shop = {
	{ itemName = "blank rune", clientId = 3147, buy = 100 },
	{ itemName = "destroy field rune", clientId = 3148, buy = 500 },
	{ itemName = "energy bomb rune", clientId = 3149, buy = 500 },
	{ itemName = "intense healing rune", clientId = 3152, buy = 500 },
	{ itemName = "cure poison rune", clientId = 3153, buy = 500 },
	{ itemName = "sudden death rune", clientId = 3155, buy = 500 },
	{ itemName = "wild growth rune", clientId = 3156, buy = 500 },
	{ itemName = "icicle rune", clientId = 3158, buy = 500 },
	{ itemName = "ultimate healing rune", clientId = 3160, buy = 500 },
	{ itemName = "avalanche rune", clientId = 3161, buy = 500 },
	{ itemName = "energy field rune", clientId = 3164, buy = 500 },
	{ itemName = "paralyse rune", clientId = 3165, buy = 500 },
	{ itemName = "energy wall rune", clientId = 3166, buy = 500 },
	{ itemName = "poison field rune", clientId = 3172, buy = 500 },
	{ itemName = "poison bomb rune", clientId = 3173, buy = 500 },
	{ itemName = "light magic missile rune", clientId = 3174, buy = 500 },
	{ itemName = "stone shower rune", clientId = 3175, buy = 500 },
	{ itemName = "poison wall rune", clientId = 3176, buy = 500 },
	{ itemName = "convince creature rune", clientId = 3177, buy = 500 },
	{ itemName = "chameleon rune", clientId = 3178, buy = 500 },
	{ itemName = "stalagmite rune", clientId = 3179, buy = 500 },
	{ itemName = "magic wall rune", clientId = 3180, buy = 500 },
	{ itemName = "holy missile rune", clientId = 3182, buy = 500 },
	{ itemName = "fire field rune", clientId = 3188, buy = 500 },
	{ itemName = "fireball rune", clientId = 3189, buy = 500 },
	{ itemName = "fire wall rune", clientId = 3190, buy = 500 },
	{ itemName = "great fireball rune", clientId = 3191, buy = 500 },
	{ itemName = "fire bomb rune", clientId = 3192, buy = 500 },
	{ itemName = "soulfire rune", clientId = 3195, buy = 500 },
	{ itemName = "disintegrate rune", clientId = 3197, buy = 500 },
	{ itemName = "heavy magic missile rune", clientId = 3198, buy = 500 },
	{ itemName = "explosion rune", clientId = 3200, buy = 500 },
	{ itemName = "thunderstorm rune", clientId = 3202, buy = 500 },
	{ itemName = "animate dead rune", clientId = 3203, buy = 500 },
	{ itemName = "sorc and druid attack rune", clientId = 17112, buy = 500 },
	{ itemName = "healing rune for druids", clientId = 17113, buy = 500 },
	{ itemName = "tiny healing rune", clientId = 17511, buy = 500 },
	{ itemName = "lightest magic missile rune", clientId = 17512, buy = 500 },
	{ itemName = "light stone shower rune", clientId = 21351, buy = 500 },
	{ itemName = "lightest missile rune", clientId = 21352, buy = 500 },
	{ itemName = "strong health potion", clientId = 236, buy = 100 },
	{ itemName = "strong mana potion", clientId = 237, buy = 100 },
	{ itemName = "great mana potion", clientId = 238, buy = 250 },
	{ itemName = "great health potion", clientId = 239, buy = 250 },
	{ itemName = "health potion", clientId = 266, buy = 50 },
	{ itemName = "mana potion", clientId = 268, buy = 50 },
	{ itemName = "berserk potion", clientId = 7439, buy = 500 },
	{ itemName = "mastermind potion", clientId = 7440, buy = 500 },
	{ itemName = "bullseye potion", clientId = 7443, buy = 500 },
	{ itemName = "great spirit potion", clientId = 7642, buy = 300 },
	{ itemName = "ultimate health potion", clientId = 7643, buy = 500 },
	{ itemName = "antidote potion", clientId = 7644, buy = 50 },
	{ itemName = "ultimate mana potion", clientId = 23373, buy = 500 },
	{ itemName = "ultimate spirit potion", clientId = 23374, buy = 600 },
	{ itemName = "supreme health potion", clientId = 23375, buy = 1000 },
	{ itemName = "magic shield potion", clientId = 35563, buy = 500 },
	{ itemName = "transcendence potion", clientId = 49271, buy = 1000 },
	{ itemName = "exercise sword", clientId = 28552, buy = 100000 },
	{ itemName = "exercise axe", clientId = 28553, buy = 100000 },
	{ itemName = "exercise club", clientId = 28554, buy = 100000 },
	{ itemName = "exercise bow", clientId = 28555, buy = 100000 },
	{ itemName = "exercise rod", clientId = 28556, buy = 100000 },
	{ itemName = "exercise wand", clientId = 28557, buy = 100000 },
	{ itemName = "durable exercise sword", clientId = 35279, buy = 400000 },
	{ itemName = "durable exercise axe", clientId = 35280, buy = 400000 },
	{ itemName = "durable exercise club", clientId = 35281, buy = 400000 },
	{ itemName = "durable exercise bow", clientId = 35282, buy = 400000 },
	{ itemName = "durable exercise rod", clientId = 35283, buy = 400000 },
	{ itemName = "durable exercise wand", clientId = 35284, buy = 400000 },
	{ itemName = "lasting exercise sword", clientId = 35285, buy = 1200000 },
	{ itemName = "lasting exercise axe", clientId = 35286, buy = 1200000 },
	{ itemName = "lasting exercise club", clientId = 35287, buy = 1200000 },
	{ itemName = "lasting exercise bow", clientId = 35288, buy = 1200000 },
	{ itemName = "lasting exercise rod", clientId = 35289, buy = 1200000 },
	{ itemName = "lasting exercise wand", clientId = 35290, buy = 1200000 },
	{ itemName = "exercise shield", clientId = 44065, buy = 100000 },
	{ itemName = "durable exercise shield", clientId = 44066, buy = 400000 },
	{ itemName = "lasting exercise shield", clientId = 44067, buy = 1200000 },
	{ itemName = "exercise wraps", clientId = 50293, buy = 100000 },
	{ itemName = "durable exercise wraps", clientId = 50294, buy = 400000 },
	{ itemName = "lasting exercise wraps", clientId = 50295, buy = 1200000 },
}

-- On buy npc shop message
npcType.onBuyItem = function(npc, player, itemId, subType, amount, ignore, inBackpacks, totalCost)
	npc:sellItem(player, itemId, amount, subType, 0, ignore, inBackpacks)
end
-- On sell npc shop message
npcType.onSellItem = function(npc, player, itemId, subtype, amount, ignore, name, totalCost)
	player:sendTextMessage(MESSAGE_TRADE, string.format("Sold %ix %s for %i gold.", amount, name, totalCost))
end
-- On check npc shop message (look item)
npcType.onCheckItem = function(npc, player, clientId, subType) end

local keywordHandler = KeywordHandler:new()
local npcHandler = NpcHandler:new(keywordHandler)

npcType.onThink = function(npc, interval)
	npcHandler:onThink(npc, interval)
end

npcType.onAppear = function(npc, creature)
	npcHandler:onAppear(npc, creature)
end

npcType.onDisappear = function(npc, creature)
	npcHandler:onDisappear(npc, creature)
end

npcType.onMove = function(npc, creature, fromPosition, toPosition)
	npcHandler:onMove(npc, creature, fromPosition, toPosition)
end

npcType.onSay = function(npc, creature, type, message)
	npcHandler:onSay(npc, creature, type, message)
end

npcType.onCloseChannel = function(npc, creature)
	npcHandler:onCloseChannel(npc, creature)
end

local greetText = "Sou o Supply Broker. Vendo todas as runas, potions e exercise weapons, sem limite. Fale 'trade' para comprar."
local function creatureSayCallback(npc, creature, type, message)
	local player = Player(creature)
	if not npcHandler:checkInteraction(npc, creature) then
		return false
	end
	if MsgContains(message, "help") or MsgContains(message, "trade") or MsgContains(message, "shop") then
		npcHandler:say(greetText, npc, creature)
	end
	return true
end

npcHandler:setCallback(CALLBACK_MESSAGE_DEFAULT, creatureSayCallback)
npcHandler:setMessage(MESSAGE_GREET, greetText)
npcHandler:setMessage(MESSAGE_FAREWELL, "Boa hunt! Volte sempre.")
npcHandler:setMessage(MESSAGE_WALKAWAY, "Boa hunt! Volte sempre.")
npcHandler:addModule(FocusModule:new(), npcConfig.name, true, true, true)

npcType:register(npcConfig)
