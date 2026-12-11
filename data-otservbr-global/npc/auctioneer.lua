-- Customizacao task-9 (servidor solo): vende equipamentos de quests/bosses de grupo (Falcon, Lion, Cobra, Ferumbras...)
-- 09/12/2026: itens SOUL (19) e GNOME (5) removidos a pedido do usuario.
local internalNpcName = "Auctioneer"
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
	lookHead = 78,
	lookBody = 79,
	lookLegs = 80,
	lookFeet = 81,
	lookAddons = 0,
}

npcConfig.flags = {
	floorchange = false,
	profession = "trader",
}
npcConfig.speechBubble = SPEECHBUBBLE_TRADE

npcConfig.shop = {
	{ itemName = "Ferumbras' amulet", clientId = 22767, buy = 4000000 },
	{ itemName = "Ferumbras' hat", clientId = 5903, buy = 4000000 },
	{ itemName = "Ferumbras' mana keg", clientId = 22769, buy = 4000000 },
	{ itemName = "Ferumbras' staff", clientId = 22764, buy = 4000000 },
	{ itemName = "Gnomevil's hat", clientId = 16205, buy = 1000000 },
	{ itemName = "alicorn headguard", clientId = 39149, buy = 2000000 },
	{ itemName = "alicorn quiver", clientId = 39150, buy = 2000000 },
	{ itemName = "alicorn ring", clientId = 39182, buy = 2000000 },
	{ itemName = "amber axe", clientId = 47375, buy = 1500000 },
	{ itemName = "amber bludgeon", clientId = 47370, buy = 1500000 },
	{ itemName = "amber bow", clientId = 47371, buy = 1500000 },
	{ itemName = "amber crossbow", clientId = 47377, buy = 1500000 },
	{ itemName = "amber cudgel", clientId = 47376, buy = 1500000 },
	{ itemName = "amber greataxe", clientId = 47369, buy = 1500000 },
	{ itemName = "amber kusarigama", clientId = 50239, buy = 1500000 },
	{ itemName = "amber rod", clientId = 47373, buy = 1500000 },
	{ itemName = "amber sabre", clientId = 47374, buy = 1500000 },
	{ itemName = "amber slayer", clientId = 47368, buy = 1500000 },
	{ itemName = "amber wand", clientId = 47372, buy = 1500000 },
	{ itemName = "arboreal crown", clientId = 39153, buy = 2000000 },
	{ itemName = "arboreal ring", clientId = 39188, buy = 2000000 },
	{ itemName = "arboreal tome", clientId = 39154, buy = 2000000 },
	{ itemName = "arcane dragon robe", clientId = 44623, buy = 1500000 },
	{ itemName = "arcanomancer folio", clientId = 39152, buy = 2000000 },
	{ itemName = "arcanomancer regalia", clientId = 39151, buy = 2000000 },
	{ itemName = "arcanomancer sigil", clientId = 39185, buy = 2000000 },
	{ itemName = "cluster of solace", clientId = 20062, buy = 300000 },
	{ itemName = "cobra amulet", clientId = 31631, buy = 2000000 },
	{ itemName = "cobra axe", clientId = 30396, buy = 2000000 },
	{ itemName = "cobra bo", clientId = 50167, buy = 2000000 },
	{ itemName = "cobra boots", clientId = 30394, buy = 2000000 },
	{ itemName = "cobra club", clientId = 30395, buy = 2000000 },
	{ itemName = "cobra crossbow", clientId = 30393, buy = 2000000 },
	{ itemName = "cobra crown", clientId = 11674, buy = 2000000 },
	{ itemName = "cobra hood", clientId = 30397, buy = 2000000 },
	{ itemName = "cobra rod", clientId = 30400, buy = 2000000 },
	{ itemName = "cobra sword", clientId = 30398, buy = 2000000 },
	{ itemName = "cobra wand", clientId = 30399, buy = 2000000 },
	{ itemName = "crown of the percht queen", clientId = 30275, buy = 1000000 },
	{ itemName = "crude umbral axe", clientId = 20070, buy = 800000 },
	{ itemName = "crude umbral blade", clientId = 20064, buy = 800000 },
	{ itemName = "crude umbral bow", clientId = 20082, buy = 800000 },
	{ itemName = "crude umbral chopper", clientId = 20073, buy = 800000 },
	{ itemName = "crude umbral crossbow", clientId = 20085, buy = 800000 },
	{ itemName = "crude umbral hammer", clientId = 20079, buy = 800000 },
	{ itemName = "crude umbral katar", clientId = 50163, buy = 800000 },
	{ itemName = "crude umbral mace", clientId = 20076, buy = 800000 },
	{ itemName = "crude umbral slayer", clientId = 20067, buy = 800000 },
	{ itemName = "crude umbral spellbook", clientId = 20088, buy = 800000 },
	{ itemName = "dauntless dragon scale armor", clientId = 44621, buy = 1500000 },
	{ itemName = "dream blossom staff", clientId = 25700, buy = 1500000 },
	{ itemName = "dream shroud", clientId = 29423, buy = 1500000 },
	{ itemName = "enchanted merudri brooch", clientId = 50154, buy = 1500000 },
	{ itemName = "enchanted pendulet", clientId = 30344, buy = 1500000 },
	{ itemName = "enchanted sleep shawl", clientId = 30342, buy = 1500000 },
	{ itemName = "enchanted theurgic amulet", clientId = 30402, buy = 1500000 },
	{ itemName = "enchanted theurgic amulet", clientId = 30403, buy = 1500000 },
	{ itemName = "enchanted turtle amulet", clientId = 39233, buy = 1500000 },
	{ itemName = "ethereal coned hat", clientId = 50188, buy = 2000000 },
	{ itemName = "ethereal ring", clientId = 50149, buy = 2000000 },
	{ itemName = "exotic amulet", clientId = 35523, buy = 1000000 },
	{ itemName = "exotic legs", clientId = 35516, buy = 1000000 },
	{ itemName = "falcon battleaxe", clientId = 28724, buy = 3000000 },
	{ itemName = "falcon bow", clientId = 28718, buy = 3000000 },
	{ itemName = "falcon circlet", clientId = 28714, buy = 3000000 },
	{ itemName = "falcon coif", clientId = 28715, buy = 3000000 },
	{ itemName = "falcon escutcheon", clientId = 28722, buy = 3000000 },
	{ itemName = "falcon greaves", clientId = 28720, buy = 3000000 },
	{ itemName = "falcon longsword", clientId = 28723, buy = 3000000 },
	{ itemName = "falcon mace", clientId = 28725, buy = 3000000 },
	{ itemName = "falcon plate", clientId = 28719, buy = 3000000 },
	{ itemName = "falcon rod", clientId = 28716, buy = 3000000 },
	{ itemName = "falcon sai", clientId = 50161, buy = 3000000 },
	{ itemName = "falcon shield", clientId = 28721, buy = 3000000 },
	{ itemName = "falcon wand", clientId = 28717, buy = 3000000 },
	{ itemName = "gold ingot", clientId = 9058, buy = 100000 },
	{ itemName = "gold token", clientId = 22721, buy = 50000 },
	{ itemName = "incandescent crown", clientId = 26189, buy = 1000000 },
	{ itemName = "jungle bow", clientId = 35518, buy = 1000000 },
	{ itemName = "jungle flail", clientId = 35514, buy = 1000000 },
	{ itemName = "jungle quiver", clientId = 35524, buy = 1000000 },
	{ itemName = "jungle rod", clientId = 35521, buy = 1000000 },
	{ itemName = "jungle survivor legs", clientId = 50186, buy = 1000000 },
	{ itemName = "jungle wand", clientId = 35522, buy = 1000000 },
	{ itemName = "lion amulet", clientId = 34158, buy = 2000000 },
	{ itemName = "lion axe", clientId = 34253, buy = 2000000 },
	{ itemName = "lion claws", clientId = 50162, buy = 2000000 },
	{ itemName = "lion hammer", clientId = 34254, buy = 2000000 },
	{ itemName = "lion longbow", clientId = 34150, buy = 2000000 },
	{ itemName = "lion longsword", clientId = 34155, buy = 2000000 },
	{ itemName = "lion plate", clientId = 34157, buy = 2000000 },
	{ itemName = "lion ring", clientId = 34080, buy = 2000000 },
	{ itemName = "lion rod", clientId = 34151, buy = 2000000 },
	{ itemName = "lion shield", clientId = 34154, buy = 2000000 },
	{ itemName = "lion spangenhelm", clientId = 34156, buy = 2000000 },
	{ itemName = "lion spellbook", clientId = 34153, buy = 2000000 },
	{ itemName = "merudri battle mail", clientId = 50264, buy = 1500000 },
	{ itemName = "merudri brooch", clientId = 50156, buy = 1500000 },
	{ itemName = "merudri nanbando", clientId = 50261, buy = 1500000 },
	{ itemName = "merudri scale mail", clientId = 50263, buy = 1500000 },
	{ itemName = "mystical dragon robe", clientId = 44624, buy = 1500000 },
	{ itemName = "pair of dreamwalkers", clientId = 29424, buy = 1500000 },
	{ itemName = "ravager's axe", clientId = 3331, buy = 2000000 },
	{ itemName = "rift bow", clientId = 22866, buy = 1500000 },
	{ itemName = "rift crossbow", clientId = 22867, buy = 1500000 },
	{ itemName = "rift lance", clientId = 22727, buy = 1500000 },
	{ itemName = "rift shield", clientId = 22726, buy = 1500000 },
	{ itemName = "silver raid token", clientId = 19083, buy = 100000 },
	{ itemName = "silver token", clientId = 22516, buy = 25000 },
	{ itemName = "spiritthorn armor", clientId = 39147, buy = 2000000 },
	{ itemName = "spiritthorn helmet", clientId = 39148, buy = 2000000 },
	{ itemName = "spiritthorn ring", clientId = 39179, buy = 2000000 },
	{ itemName = "boss teleport crystal", clientId = 48179, buy = 500000 },
	-- CUSTOM (2026-12-11): city teleporter (item 48197) - teleporta para o templo de qualquer cidade.
	{ itemName = "city teleport globe", clientId = 48197, buy = 500000 },
	{ itemName = "temple teleport scroll", clientId = 25718, buy = 100000 },
	{ itemName = "umbral axe", clientId = 20071, buy = 800000 },
	{ itemName = "umbral blade", clientId = 20065, buy = 800000 },
	{ itemName = "umbral bow", clientId = 20083, buy = 800000 },
	{ itemName = "umbral chopper", clientId = 20074, buy = 800000 },
	{ itemName = "umbral crossbow", clientId = 20086, buy = 800000 },
	{ itemName = "umbral hammer", clientId = 20080, buy = 800000 },
	{ itemName = "umbral katar", clientId = 50164, buy = 800000 },
	{ itemName = "umbral mace", clientId = 20077, buy = 800000 },
	{ itemName = "umbral master axe", clientId = 20072, buy = 800000 },
	{ itemName = "umbral master bow", clientId = 20084, buy = 800000 },
	{ itemName = "umbral master chopper", clientId = 20075, buy = 800000 },
	{ itemName = "umbral master crossbow", clientId = 20087, buy = 800000 },
	{ itemName = "umbral master hammer", clientId = 20081, buy = 800000 },
	{ itemName = "umbral master katar", clientId = 50165, buy = 800000 },
	{ itemName = "umbral master mace", clientId = 20078, buy = 800000 },
	{ itemName = "umbral master slayer", clientId = 20069, buy = 800000 },
	{ itemName = "umbral master spellbook", clientId = 20090, buy = 800000 },
	{ itemName = "umbral masterblade", clientId = 20066, buy = 800000 },
	{ itemName = "umbral slayer", clientId = 20068, buy = 800000 },
	{ itemName = "umbral spellbook", clientId = 20089, buy = 800000 },
	{ itemName = "unerring dragon scale armor", clientId = 44622, buy = 1500000 },
	{ itemName = "unrealized dream", clientId = 20264, buy = 500000 },
	{ itemName = "vampire lord token", clientId = 8192, buy = 200000 },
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

local greetText = "Sou o Auctioneer. Vendo equipamentos de quests e bosses de grupo: Falcon, Lion, Cobra, Ferumbras e mais. Fale 'trade' para ver."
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
