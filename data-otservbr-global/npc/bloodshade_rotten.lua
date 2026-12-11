local internalNpcName = "Bloodshade Rotten"
local npcType = Game.createNpcType(internalNpcName)
local npcConfig = {}

local npcName = "A Bloodshade"
npcConfig.name = npcName
npcConfig.description = npcName

npcConfig.health = 100
npcConfig.maxHealth = npcConfig.health
npcConfig.walkInterval = 0
npcConfig.walkRadius = 0

npcConfig.outfit = {
	lookType = 1414,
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
	npcHandler:onSay(npc, creature, type, message)
end

local function creatureSayCallback(npc, creature, type, message)
	local player = Player(creature)
	local playerId = player:getId()

	if not npcHandler:checkInteraction(npc, creature) then
		return false
	end

	message = message:lower()
	local TR = RottenBloodTaints
	local kv = TR.kv(player)

	-- {manage}: limpeza das maldicoes. OFICIAL
	-- (https://tibia.gg/en/wiki/rotten-blood): "A Bloodshade can clear your
	-- taints (manage) once every 68 hours"; TibiaQA: "After 68 hours of getting
	-- a taint, players are able to reset them by talking to A Bloodshade."
	-- Este bloco tem que vir ANTES do "access == 5", porque quem ja' comecou a
	-- quest (access 5) tambem precisa do manage.
	if MsgContains(message, "manage") or MsgContains(message, "taint") or MsgContains(message, "taints") then
		local regular, final, total = TR.state(player)
		if total <= 0 then
			npcHandler:say("You carry no taint of my master, mortal.", npc, creature)
			npcHandler:setTopic(playerId, 0)
			return true
		end

		local can, secondsLeft = TR.canReset(player)
		if not can then
			npcHandler:say("The taint still clings to you, mortal. Come back in " ..
				TR.formatClock(secondsLeft) .. " and I shall cleanse it.", npc, creature)
			npcHandler:setTopic(playerId, 0)
			return true
		end

		npcHandler:say({
			"Your taint can be cleansed, mortal. You carry " .. regular .. " regular taint(s)" ..
				(final > 0 and " and the final taint of my master" or "") .. " - " ..
				total .. "/" .. TR.MAX .. ".",
			"Say {yes} to cleanse the regular taints" ..
				(final > 0 and ", or {all} to also cleanse the final one" or "") .. ".",
		}, npc, creature)
		npcHandler:setTopic(playerId, 1)
		return true
	end

	if npcHandler:getTopic(playerId) == 1 and (MsgContains(message, "yes") or MsgContains(message, "all")) then
		local includeFinal = MsgContains(message, "all")
		local regular, final, total = TR.state(player)
		if total <= 0 then
			npcHandler:say("You carry no taint of my master, mortal.", npc, creature)
			npcHandler:setTopic(playerId, 0)
			return true
		end
		TR.reset(player, includeFinal)
		if includeFinal then
			npcHandler:say("All your taints are cleansed, mortal. The blood god forgets you.", npc, creature)
		else
			npcHandler:say("Your " .. regular .. " regular taint(s) are cleansed" ..
				(final > 0 and ". The final taint of my master remains." or "."), npc, creature)
		end
		logger.info("[rotten-taint] {} limpou maldicoes (regular={}, final={}, all={})",
			player:getName(), regular, final, tostring(includeFinal))
		npcHandler:setTopic(playerId, 0)
		return true
	end

	local access = kv:get("access") or 0
	if access == 5 then
		npcHandler:say("You already have started this quest.", npc, creature)
		npcHandler:setTopic(playerId, 0)
		return true
	end

	if MsgContains(message, "quest") then
		npcHandler:say({
			"First you must fight the two pairs of evil twins that lurk in the realm beyond here. ...",
			"Only when you are victorious over all four of them, your path to the source of vileness, the path to Bakragore will be opened. ...",
			"And even this victory will only be the beginning.",
		}, npc, creature)
		kv:set("access", 5)
	end

	return true
end

npcHandler:setMessage(MESSAGE_GREET, "Mortal! If you are on a {quest} to serve the blood god, my master - be greeted!")
npcHandler:setMessage(MESSAGE_WALKAWAY, "Bye.")
npcHandler:setMessage(MESSAGE_FAREWELL, "Bye, |PLAYERNAME|.")

npcHandler:setCallback(CALLBACK_MESSAGE_DEFAULT, creatureSayCallback)
npcHandler:addModule(FocusModule:new(), npcConfig.name, true, true, true)

npcType:register(npcConfig)
