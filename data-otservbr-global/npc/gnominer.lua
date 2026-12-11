local internalNpcName = "Gnominer"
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
	{ text = "Operation challenger needs brave adventurers!" },
	{ text = "Ask me about the {challenger} missions." },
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

local function giveMission(npc, creature, player, key)
	PrimalOrdeal.setMission(player, key, 1)
	npcHandler:say(PrimalOrdeal.MISSION_GIVEN[key] or "Report back to me once you are done.", npc, creature)
end

local function challengerCallback(npc, creature, player)
	if not PrimalOrdeal.questStarted(player) then
		PrimalOrdeal.startQuest(player)
		npcHandler:say({
			"Greetings on Gnomprona and welcome to operation challenger. ...",
			"Gnomcruiter did not send you? Never mind, consider yourself conscripted now.",
			PrimalOrdeal.MISSION_GIVEN.FairyTrails,
		}, npc, creature)
		PrimalOrdeal.setMission(player, "Enlist", 3)
		PrimalOrdeal.setMission(player, "FairyTrails", 1)
		return true
	end

	local key, value = PrimalOrdeal.currentMission(player)
	if not key then
		local pending = PrimalOrdeal.pendingMissions(player)
		if #pending > 0 then
			npcHandler:say({
				"Your log says you are done, but some of our sites are still a mess. Feel free to help out again.",
				PrimalOrdeal.MISSION_HINT[pending[1]],
			}, npc, creature)
		else
			npcHandler:say("You completed every mission of operation challenger. Gnomprona is in your debt, |PLAYERNAME|! Ask me for a {hint} any time.", npc, creature)
		end
		return true
	end

	if value == 0 then
		giveMission(npc, creature, player, key)
		return true
	end

	-- mission 1 has no objective of its own: reporting to Gnominer completes it
	if value == 1 and key == "Enlist" then
		PrimalOrdeal.setMission(player, key, 3)
		npcHandler:say(PrimalOrdeal.MISSION_DONE.Enlist, npc, creature)
		local nextKey = PrimalOrdeal.currentMission(player)
		if nextKey and PrimalOrdeal.getMission(player, nextKey) == 0 then
			giveMission(npc, creature, player, nextKey)
		end
		return true
	end

	if value == 1 then
		local hint = PrimalOrdeal.MISSION_HINT[key]
		if hint then
			npcHandler:say("Not yet, |PLAYERNAME|. " .. hint, npc, creature)
		else
			npcHandler:say("Not yet, |PLAYERNAME|. Keep going.", npc, creature)
		end
		return true
	end

	-- value == 2: objective reached, report in
	PrimalOrdeal.setMission(player, key, 3)
	local done = PrimalOrdeal.MISSION_DONE[key]
	if done then
		npcHandler:say(done, npc, creature)
	end

	local nextKey, nextValue = PrimalOrdeal.currentMission(player)
	if nextKey and nextValue == 0 then
		giveMission(npc, creature, player, nextKey)
	end
	return true
end

local function creatureSayCallback(npc, creature, type, message)
	local player = Player(creature)

	if not player then
		return false
	end

	if MsgContains(message, "challenger") or MsgContains(message, "mission") then
		return challengerCallback(npc, creature, player)
	end

	if MsgContains(message, "hint") then
		local key = PrimalOrdeal.currentMission(player)
		local hint = key and PrimalOrdeal.MISSION_HINT[key]
		if not hint then
			local pending = PrimalOrdeal.pendingMissions(player)
			hint = pending[1] and PrimalOrdeal.MISSION_HINT[pending[1]]
		end
		npcHandler:say(hint or "Everything is done, |PLAYERNAME|. Enjoy Gnomprona!", npc, creature)
		return true
	end

	if MsgContains(message, "gnomcruiter") then
		npcHandler:say("Gnomcruiter recruits the adventurers back in Edron. He is the one who sends them to me.", npc, creature)
		return true
	end

	if MsgContains(message, "candy") or MsgContains(message, "gnomfurry") then
		npcHandler:say("Gnomfurry sells candy lures just south of the steamboat. The fairies love them.", npc, creature)
		return true
	end

	if MsgContains(message, "hazard") or MsgContains(message, "gnomadness") then
		npcHandler:say("Gnomadness hands out hazard levels once the Magma Bubble is dealt with. Ask her about the {hazard} system.", npc, creature)
		return true
	end

	if MsgContains(message, "magma bubble") or MsgContains(message, "volcano") then
		npcHandler:say("The Magma Bubble sits in the volcano. Bring four friends - and keep the crystallomancer alive!", npc, creature)
		return true
	end

	if MsgContains(message, "primal menace") then
		npcHandler:say("The Primal Menace roams the gardens. Only the most hardened adventurers face it.", npc, creature)
		return true
	end

	return true
end

keywordHandler:addGreetKeyword({ "hi" }, { npcHandler = npcHandler, text = "Greetings on Gnomprona and welcome to operation {challenger}." })
keywordHandler:addAliasKeyword({ "hello" })

npcHandler:setMessage(MESSAGE_GREET, "Greetings on Gnomprona and welcome to operation {challenger}.")
npcHandler:setMessage(MESSAGE_FAREWELL, "Stay safe out there.")
npcHandler:setMessage(MESSAGE_WALKAWAY, "Stay safe out there.")
npcHandler:setCallback(CALLBACK_MESSAGE_DEFAULT, creatureSayCallback)
npcHandler:addModule(FocusModule:new(), npcConfig.name, true, true, true)

-- npcType registering the npcConfig table
npcType:register(npcConfig)
