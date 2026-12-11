-- Customizacao task-9 (servidor solo): Teleport Broker (itens de teleporte)
-- CUSTOM agent-73 (2026-12-07): vende o "tier up crystal" (item 49909) por
-- 10.000 forge dusts. Dust NAO e item: e o resource RESOURCE_FORGE_DUST do
-- jogador (player:getForgeDusts/removeForgeDusts). O preco do shop (10.000) e
-- so o gate do C++ (Npc::onPlayerBuyItem exige getMoney()+bank >= preco ANTES
-- do Lua); o gold NAO e gasto - o que sai sao 10.000 dusts no onBuyItem.
-- Tambem ha o caminho por dialogo ("tier up" / "tier up buy"), que nao depende
-- de gold nenhum.
local internalNpcName = "Teleport Broker"
local npcType = Game.createNpcType(internalNpcName)
local npcConfig = {}

local TIER_UP_ITEM = 49909
local TIER_UP_DUST_COST = 1000   -- 08/12/2026: era 10000 (o usuario pediu 1k)

npcConfig.name = internalNpcName
npcConfig.description = internalNpcName

npcConfig.health = 100
npcConfig.maxHealth = npcConfig.health
npcConfig.walkInterval = 2000
npcConfig.walkRadius = 2

npcConfig.outfit = {
	lookType = 130,
	lookHead = 114,
	lookBody = 94,
	lookLegs = 113,
	lookFeet = 76,
	lookAddons = 0,
}

npcConfig.flags = {
	floorchange = false,
	profession = "trader",
}
npcConfig.speechBubble = SPEECHBUBBLE_TRADE

npcConfig.shop = {
	{ itemName = "boss teleport crystal", clientId = 48179, buy = 500000 },
	-- CUSTOM (2026-12-11): city teleporter (item 48197) - teleporta para o templo de qualquer cidade.
	{ itemName = "city teleport globe", clientId = 48197, buy = 500000 },
	{ itemName = "temple teleport scroll", clientId = 25718, buy = 100000 },
	{ itemName = "torn piece of paper", clientId = 644, buy = 100000 },
	{ itemName = "loot bag", clientId = 11698, buy = 100000 },
	-- Customizacao (servidor solo): mochila de 100 slots (item 53074, items.xml)
	{ itemName = "backpack of 100 slots", clientId = 53074, buy = 500000, sell = 250000 },
	-- CUSTOM agent-73: tier up crystal (item 49909) - custa 1.000 forge dusts (era 10.000).
	-- Preco 10.000 = gate de gold do C++ (nao e gasto); o dust e cobrado no onBuyItem.
	{ itemName = "tier up crystal", clientId = TIER_UP_ITEM, buy = TIER_UP_DUST_COST },
}

-- Compra do tier up crystal: cobra TIER_UP_DUST_COST forge dusts por unidade.
-- Ordem: confere dust -> entrega o item -> so entao debita (se addItem falhar,
-- nada e cobrado).
local function buyTierUp(player, amount)
	local buyAmount = (type(amount) == "number" and amount > 0) and amount or 1
	local dust = player:getForgeDusts()
	local cost = TIER_UP_DUST_COST * buyAmount
	if dust < cost then
		player:sendTextMessage(MESSAGE_TRADE, string.format(
			"O tier up crystal custa %d forge dusts cada (voce tem %d).", TIER_UP_DUST_COST, dust))
		return false
	end
	local added = player:addItem(TIER_UP_ITEM, buyAmount)
	if not added then
		player:sendTextMessage(MESSAGE_TRADE, "Sem espaco ou capacidade para o tier up crystal (nada foi cobrado).")
		return false
	end
	player:removeForgeDusts(cost)
	player:sendTextMessage(MESSAGE_TRADE, string.format(
		"Bought %dx tier up crystal for %d forge dusts. Dust: %d -> %d.",
		buyAmount, cost, dust, player:getForgeDusts()))
	logger.info("[teleport-broker] tier-up player={} amount={} dust_before={} dust_after={}",
		player:getName(), buyAmount, dust, player:getForgeDusts())
	return true
end

npcType.onBuyItem = function(npc, player, itemId, subType, amount, ignore, inBackpacks, totalCost)
	-- fallback: se o cliente mandar amount 0/nil, entrega 1 (evita "Bought 0x ... for 0 gold")
	local buyAmount = (type(amount) == "number" and amount > 0) and amount or 1
	logger.info("[teleport-broker] onBuyItem player={} itemId={} subType={} amount={} ignore={} inBackpacks={} totalCost={} -> sell {}",
		player:getName(), tostring(itemId), tostring(subType), tostring(amount), tostring(ignore), tostring(inBackpacks), tostring(totalCost), buyAmount)
	if itemId == TIER_UP_ITEM then
		-- nao usa npc:sellItem: ele debitaria gold. Aqui a moeda e o forge dust.
		buyTierUp(player, buyAmount)
		return
	end
	npc:sellItem(player, itemId, buyAmount, subType, 0, ignore, inBackpacks)
end
npcType.onSellItem = function(npc, player, itemId, subtype, amount, ignore, name, totalCost)
	player:sendTextMessage(MESSAGE_TRADE, string.format("Sold %ix %s for %i gold.", amount, name, totalCost))
end
npcType.onCheckItem = function(npc, player, clientId, subType) end

local keywordHandler = KeywordHandler:new()
local npcHandler = NpcHandler:new(keywordHandler)

npcType.onThink = function(npc, interval) npcHandler:onThink(npc, interval) end
npcType.onAppear = function(npc, creature) npcHandler:onAppear(npc, creature) end
npcType.onDisappear = function(npc, creature) npcHandler:onDisappear(npc, creature) end
npcType.onMove = function(npc, creature, fromPosition, toPosition) npcHandler:onMove(npc, creature, fromPosition, toPosition) end
npcType.onSay = function(npc, creature, type, message) npcHandler:onSay(npc, creature, type, message) end
npcType.onCloseChannel = function(npc, creature) npcHandler:onCloseChannel(npc, creature) end

local greetText = "Sou o Teleport Broker. Vendo: City Teleporter (city teleport globe), Boss Teleporter (teleport crystal), Temple Teleporter (temple teleport scroll), Hunt Teleporter (torn piece of paper), Loot Bag, Backpack of 100 slots e o Tier Up Crystal (sobe +1 tier de armadura por 10.000 forge dusts). Fale 'trade' ou 'tier up'."
local function creatureSayCallback(npc, creature, type, message)
	local player = Player(creature)
	if not npcHandler:checkInteraction(npc, creature) then
		return false
	end
	if MsgContains(message, "help") or MsgContains(message, "trade") or MsgContains(message, "shop") then
		npcHandler:say(greetText, npc, creature)
		return true
	end
	if MsgContains(message, "tier") then
		if MsgContains(message, "buy") or MsgContains(message, "comprar") or MsgContains(message, "yes") or MsgContains(message, "sim") then
			buyTierUp(player, 1)
		else
			npcHandler:say(string.format(
				"O Tier Up Crystal (item que sobe +1 tier de uma armadura, ate 10) custa %d forge dusts. Voce tem %d dusts. Diga 'tier up buy' para comprar 1.",
				TIER_UP_DUST_COST, player:getForgeDusts()), npc, creature)
		end
		return true
	end
	return true
end

npcHandler:setCallback(CALLBACK_MESSAGE_DEFAULT, creatureSayCallback)
npcHandler:setMessage(MESSAGE_GREET, greetText)
npcHandler:setMessage(MESSAGE_FAREWELL, "Boa hunt! Volte sempre.")
npcHandler:setMessage(MESSAGE_WALKAWAY, "Boa hunt! Volte sempre.")
npcHandler:addModule(FocusModule:new(), npcConfig.name, true, true, true)

npcType:register(npcConfig)
