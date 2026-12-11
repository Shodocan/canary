local internalNpcName = "Gnomcruiter"
local npcType = Game.createNpcType(internalNpcName)
local npcConfig = {}

npcConfig.name = internalNpcName
npcConfig.description = internalNpcName

npcConfig.health = 100
npcConfig.maxHealth = npcConfig.health
npcConfig.walkInterval = 2000
npcConfig.walkRadius = 2

npcConfig.outfit = {
	lookType = 493,
	lookHead = 79,
	lookBody = 81,
	lookLegs = 81,
	lookFeet = 94,
	lookAddons = 0,
}

npcConfig.flags = {
	floorchange = false,
	profession = "normal",
}
npcConfig.speechBubble = SPEECHBUBBLE_NORMAL

npcConfig.voices = {
	interval = 15000,
	chance = 50,
	{ text = "Join the gnomish expedition corps!" },
	{ text = "Gnomprona is full of wonders - and dangers." },
}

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

	if MsgContains(message, "join") or MsgContains(message, "talented") or MsgContains(message, "expedition") then
		if PrimalOrdeal.questStarted(player) then
			npcHandler:say("You are already conscripted, |PLAYERNAME|. Take the steamboat in Cormaya to Gnomprona and report to Gnominer.", npc, creature)
			return true
		end
		npcHandler:say("Are you interested in joining the efforts of the gnomish expedition corps?", npc, creature)
		npcHandler:setTopic(playerId, 1)
		return true
	end

	if npcHandler:getTopic(playerId) == 1 and MsgContains(message, "yes") then
		if not player:isPremium() then
			npcHandler:say("I am sorry, only premium adventurers may join the expedition.", npc, creature)
			npcHandler:setTopic(playerId, 0)
			return true
		end
		if player:getLevel() < PrimalOrdeal.requiredLevel() then
			npcHandler:say(string.format("You look a bit inexperienced. Come back when you reached level %d.", PrimalOrdeal.requiredLevel()), npc, creature)
			npcHandler:setTopic(playerId, 0)
			return true
		end

		PrimalOrdeal.startQuest(player)
		npcHandler:say({
			"Great! Consider yourself conscripted. ...",
			"So get to the steamboat that is on the isle ... I guess you call it Cormaya, and ask Gurbasch for a passage to Gnomprona. ...",
			"Once you arrived, report to Gnominer south of the landing site. He runs operation challenger and will keep you busy.",
		}, npc, creature)
		npcHandler:setTopic(playerId, 0)
		return true
	end

	if MsgContains(message, "gnomprona") then
		npcHandler:say("Gnomprona is the new gnomish colony far, far away. Gurbasch in Cormaya offers a passage there.", npc, creature)
		return true
	end

	if MsgContains(message, "gnominer") then
		npcHandler:say("Gnominer coordinates operation challenger on Gnomprona. Report to him once you arrived.", npc, creature)
		return true
	end

	if MsgContains(message, "challenger") then
		npcHandler:say("Operation challenger is our training programme on Gnomprona. Speak to Gnominer about it.", npc, creature)
		return true
	end

	return true
end

keywordHandler:addGreetKeyword({ "hi" }, { npcHandler = npcHandler, text = "Oh, hello. You might be one of the talented adventurers we are looking for!" })
keywordHandler:addAliasKeyword({ "hello" })

npcHandler:setMessage(MESSAGE_GREET, "Oh, hello. You might be one of the {talented} adventurers we are looking for!")
npcHandler:setMessage(MESSAGE_FAREWELL, "Good luck out there.")
npcHandler:setMessage(MESSAGE_WALKAWAY, "Good luck out there.")
npcHandler:setCallback(CALLBACK_MESSAGE_DEFAULT, creatureSayCallback)
npcHandler:addModule(FocusModule:new(), npcConfig.name, true, true, true)

-- npcType registering the npcConfig table
npcType:register(npcConfig)
