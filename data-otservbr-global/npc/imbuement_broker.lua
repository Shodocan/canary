-- Customizacao task-9 (servidor solo): vende itens de imbuiment (basic/intricate/powerful) e gold/silver tokens
local internalNpcName = "Imbuement Broker"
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
	lookHead = 57,
	lookBody = 60,
	lookLegs = 95,
	lookFeet = 114,
	lookAddons = 0,
}

npcConfig.flags = {
	floorchange = false,
	profession = "trader",
}
npcConfig.speechBubble = SPEECHBUBBLE_TRADE

npcConfig.shop = {
	{ itemName = "green dragon leather", clientId = 5877, buy = 5000 },
	{ itemName = "green dragon scale", clientId = 5920, buy = 15000 },
	{ itemName = "demon horn", clientId = 5954, buy = 50000 },
	{ itemName = "bloody pincers", clientId = 9633, buy = 15000 },
	{ itemName = "elvish talisman", clientId = 9635, buy = 5000 },
	{ itemName = "fiery heart", clientId = 9636, buy = 5000 },
	{ itemName = "cultish mask", clientId = 9638, buy = 15000 },
	{ itemName = "cultish robe", clientId = 9639, buy = 5000 },
	{ itemName = "poisonous slime", clientId = 9640, buy = 15000 },
	{ itemName = "piece of scarab shell", clientId = 9641, buy = 5000 },
	{ itemName = "wyvern talisman", clientId = 9644, buy = 5000 },
	{ itemName = "demonic skeletal hand", clientId = 9647, buy = 15000 },
	{ itemName = "polar bear paw", clientId = 9650, buy = 50000 },
	{ itemName = "war crystal", clientId = 9654, buy = 50000 },
	{ itemName = "cyclops toe", clientId = 9657, buy = 5000 },
	{ itemName = "mystical hourglass", clientId = 9660, buy = 50000 },
	{ itemName = "frosty heart", clientId = 9661, buy = 5000 },
	{ itemName = "piece of dead brain", clientId = 9663, buy = 50000 },
	{ itemName = "wyrm scale", clientId = 9665, buy = 50000 },
	{ itemName = "vampire teeth", clientId = 9685, buy = 5000 },
	{ itemName = "swamp grass", clientId = 9686, buy = 5000 },
	{ itemName = "ghostly tissue", clientId = 9690, buy = 5000 },
	{ itemName = "lion's mane", clientId = 9691, buy = 5000 },
	{ itemName = "snake skin", clientId = 9694, buy = 15000 },
	{ itemName = "orc tooth", clientId = 10196, buy = 5000 },
	{ itemName = "tarantula egg", clientId = 10281, buy = 15000 },
	{ itemName = "winter wolf fur", clientId = 10295, buy = 5000 },
	{ itemName = "metal spike", clientId = 10298, buy = 50000 },
	{ itemName = "compass", clientId = 10302, buy = 15000 },
	{ itemName = "hellspawn tail", clientId = 10304, buy = 50000 },
	{ itemName = "thick fur", clientId = 10307, buy = 15000 },
	{ itemName = "strand of medusa hair", clientId = 10309, buy = 50000 },
	{ itemName = "sabretooth", clientId = 10311, buy = 15000 },
	{ itemName = "warmaster's wristguards", clientId = 10405, buy = 50000 },
	{ itemName = "petrified scream", clientId = 10420, buy = 50000 },
	{ itemName = "protective charm", clientId = 11444, buy = 5000 },
	{ itemName = "battle stone", clientId = 11447, buy = 15000 },
	{ itemName = "broken shamanic staff", clientId = 11452, buy = 15000 },
	{ itemName = "elven scouting glass", clientId = 11464, buy = 5000 },
	{ itemName = "flask of embalming fluid", clientId = 11466, buy = 5000 },
	{ itemName = "pile of grave earth", clientId = 11484, buy = 5000 },
	{ itemName = "mantassin tail", clientId = 11489, buy = 15000 },
	{ itemName = "rope belt", clientId = 11492, buy = 5000 },
	{ itemName = "draken sulphur", clientId = 11658, buy = 50000 },
	{ itemName = "brimstone fangs", clientId = 11702, buy = 50000 },
	{ itemName = "brimstone shell", clientId = 11703, buy = 15000 },
	{ itemName = "deepling warts", clientId = 14012, buy = 50000 },
	{ itemName = "crawler head plating", clientId = 14079, buy = 15000 },
	{ itemName = "waspoid wing", clientId = 14081, buy = 50000 },
	{ itemName = "blazing bone", clientId = 16131, buy = 15000 },
	{ itemName = "damselfly wing", clientId = 17458, buy = 5000 },
	{ itemName = "piece of swampling wood", clientId = 17823, buy = 5000 },
	{ itemName = "rorc feather", clientId = 18993, buy = 5000 },
	{ itemName = "elven hoof", clientId = 18994, buy = 15000 },
	{ itemName = "frazzle skin", clientId = 20199, buy = 50000 },
	{ itemName = "silencer claws", clientId = 20200, buy = 15000 },
	{ itemName = "goosebump leather", clientId = 20205, buy = 50000 },
	{ itemName = "slime heart", clientId = 21194, buy = 50000 },
	{ itemName = "moohtant horn", clientId = 21200, buy = 50000 },
	{ itemName = "mooh'tah shell", clientId = 21202, buy = 15000 },
	{ itemName = "seacrest hair", clientId = 21801, buy = 15000 },
	{ itemName = "peacock feather fan", clientId = 21975, buy = 15000 },
	{ itemName = "gloom wolf fur", clientId = 22007, buy = 15000 },
	{ itemName = "wereboar hooves", clientId = 22053, buy = 5000 },
	{ itemName = "ogre nose ring", clientId = 22189, buy = 15000 },
	{ itemName = "vexclaw talon", clientId = 22728, buy = 50000 },
	{ itemName = "some grimeleech wings", clientId = 22730, buy = 50000 },
	{ itemName = "crystallized anger", clientId = 23507, buy = 15000 },
	{ itemName = "energy vein", clientId = 23508, buy = 50000 },
	{ itemName = "fairy wings", clientId = 25694, buy = 5000 },
	{ itemName = "little bowl of myrrh", clientId = 25702, buy = 15000 },
	{ itemName = "quill", clientId = 28567, buy = 50000 },
	{ itemName = "gold-brocaded cloth", clientId = 40529, buy = 50000 },
	{ itemName = "powerful bash scroll", clientId = 51444, buy = 100000 },
	{ itemName = "powerful blockade scroll", clientId = 51445, buy = 100000 },
	{ itemName = "powerful chop scroll", clientId = 51446, buy = 100000 },
	{ itemName = "powerful cloud fabric scroll", clientId = 51447, buy = 100000 },
	{ itemName = "powerful demon presence scroll", clientId = 51448, buy = 100000 },
	{ itemName = "powerful dragon hide scroll", clientId = 51449, buy = 100000 },
	{ itemName = "powerful electrify scroll", clientId = 51450, buy = 100000 },
	{ itemName = "powerful epiphany scroll", clientId = 51451, buy = 100000 },
	{ itemName = "powerful featherweight scroll", clientId = 51452, buy = 100000 },
	{ itemName = "powerful frost scroll", clientId = 51453, buy = 100000 },
	{ itemName = "powerful lich shroud scroll", clientId = 51454, buy = 100000 },
	{ itemName = "powerful precision scroll", clientId = 51455, buy = 100000 },
	{ itemName = "powerful punch scroll", clientId = 51456, buy = 100000 },
	{ itemName = "powerful quara scale scroll", clientId = 51457, buy = 100000 },
	{ itemName = "powerful reap scroll", clientId = 51458, buy = 100000 },
	{ itemName = "powerful scorch scroll", clientId = 51459, buy = 100000 },
	{ itemName = "powerful slash scroll", clientId = 51460, buy = 100000 },
	{ itemName = "powerful snake skin scroll", clientId = 51461, buy = 100000 },
	{ itemName = "powerful strike scroll", clientId = 51462, buy = 100000 },
	{ itemName = "powerful swiftness scroll", clientId = 51463, buy = 100000 },
	{ itemName = "powerful vampirism scroll", clientId = 51464, buy = 100000 },
	{ itemName = "powerful venom scroll", clientId = 51465, buy = 100000 },
	{ itemName = "powerful void scroll", clientId = 51467, buy = 100000 },
	{ itemName = "intricate bash scroll", clientId = 51724, buy = 25000 },
	{ itemName = "intricate blockade scroll", clientId = 51725, buy = 25000 },
	{ itemName = "intricate chop scroll", clientId = 51726, buy = 25000 },
	{ itemName = "intricate cloud fabric scroll", clientId = 51727, buy = 25000 },
	{ itemName = "intricate demon presence scroll", clientId = 51728, buy = 25000 },
	{ itemName = "intricate dragon hide scroll", clientId = 51729, buy = 25000 },
	{ itemName = "intricate electrify scroll", clientId = 51730, buy = 25000 },
	{ itemName = "intricate epiphany scroll", clientId = 51731, buy = 25000 },
	{ itemName = "intricate featherweight scroll", clientId = 51732, buy = 25000 },
	{ itemName = "intricate frost scroll", clientId = 51733, buy = 25000 },
	{ itemName = "intricate lich shroud scroll", clientId = 51734, buy = 25000 },
	{ itemName = "intricate precision scroll", clientId = 51735, buy = 25000 },
	{ itemName = "intricate punch scroll", clientId = 51736, buy = 25000 },
	{ itemName = "intricate quara scale scroll", clientId = 51737, buy = 25000 },
	{ itemName = "intricate reap scroll", clientId = 51738, buy = 25000 },
	{ itemName = "intricate scorch scroll", clientId = 51739, buy = 25000 },
	{ itemName = "intricate slash scroll", clientId = 51740, buy = 25000 },
	{ itemName = "intricate snake skin scroll", clientId = 51741, buy = 25000 },
	{ itemName = "intricate strike scroll", clientId = 51742, buy = 25000 },
	{ itemName = "intricate swiftness scroll", clientId = 51743, buy = 25000 },
	{ itemName = "intricate vampirism scroll", clientId = 51744, buy = 25000 },
	{ itemName = "intricate venom scroll", clientId = 51745, buy = 25000 },
	{ itemName = "intricate void scroll", clientId = 51747, buy = 25000 },
	{ itemName = "gold token", clientId = 22721, buy = 50000 },
	{ itemName = "silver token", clientId = 22516, buy = 25000 },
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

local greetText = "Sou o Imbuement Broker. Vendo qualquer item de imbuiment e gold/silver tokens. Fale 'trade' para comprar."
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
