local internalNpcName = "Nagging Naga"
local npcType = Game.createNpcType(internalNpcName)
local npcConfig = {}

npcConfig.name = internalNpcName
npcConfig.description = internalNpcName

npcConfig.health = 100
npcConfig.maxHealth = npcConfig.health
npcConfig.walkInterval = 2000
npcConfig.walkRadius = 2

npcConfig.outfit = {
	lookType = 1204,
	lookHead = 0,
	lookBody = 0,
	lookLegs = 0,
	lookFeet = 0,
	lookAddons = 0,
}

npcConfig.flags = {
	floorchange = false,
	profession = "normal",
}
npcConfig.speechBubble = SPEECHBUBBLE_NORMAL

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
	local player = Player(creature)
	if player and type == TALKTYPE_SAY and npc:isInteractingWithPlayer(player) then
		npc:removePlayerInteraction(player)
	end
	npcHandler:onSay(npc, creature, type, message)
end

npcType.onCloseChannel = function(npc, creature)
	npcHandler:onCloseChannel(npc, creature)
end

local function creatureSayCallback(npc, creature, type, message)
	local player = Player(creature)
	local playerId = player:getId()

	if not player then
		return false
	end

	if MsgContains(message, "artifact") or MsgContains(message, "artefact") then
		if PrimalOrdeal.isInMission(player, "SnakesOnAPlain") then
			npcHandler:say({
				"An artefact for the gnomes? Ssss... yes, I do remember one of those.",
				"Take this resonance shard to your gnomish friend. It should keep that volcano of theirs quiet for a while.",
			}, npc, creature)
			PrimalOrdeal.completeObjective(player, "SnakesOnAPlain", "You received the naga artefact. Report back to Gnominer.")
			return true
		end
		npcHandler:say("Ssss... an artefact? The gnomes on Gnomprona asked about one too. Talk to their foreman Gnominer first.", npc, creature)
		return true
	end

	if MsgContains(message, "gnomprona") or MsgContains(message, "gnome") then
		npcHandler:say("Those little folk dig too deep, ssss. Their volcano rumbles because of it.", npc, creature)
		return true
	end

	return true
end

keywordHandler:addGreetKeyword({ "hi" }, { npcHandler = npcHandler, text = "Ssss... hello traveller. What brings you to Marapur?" })
keywordHandler:addAliasKeyword({ "hello" })

npcHandler:setMessage(MESSAGE_GREET, "Ssss... hello traveller. What brings you to Marapur?")
npcHandler:setMessage(MESSAGE_FAREWELL, "Ssss... farewell.")
npcHandler:setMessage(MESSAGE_WALKAWAY, "Ssss... farewell.")
npcHandler:setCallback(CALLBACK_MESSAGE_DEFAULT, creatureSayCallback)
npcHandler:addModule(FocusModule:new(), npcConfig.name, true, true, true)

-- npcType registering the npcConfig table
npcType:register(npcConfig)
