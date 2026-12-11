local callback = EventCallback("TaskboardPlayerOnKill")

function callback.playerOnKill(player, monster)
	local taskboard = rawget(_G, "Taskboard")
	if not taskboard or not taskboard.isEnabled() or not player or not monster then
		return
	end

	local monsterType = monster:getType()
	if not monsterType then
		return
	end

	local isRewardBoss = false
	if type(monsterType.isRewardBoss) == "function" then
		local ok, result = pcall(monsterType.isRewardBoss, monsterType)
		isRewardBoss = ok and result == true
	end
	if isRewardBoss then
		return
	end

	-- Monstro SEM bestiary (ex.: bosses da Soul War) faz monsterType:raceId()
	-- estourar "Monster race id not exists" e sujar o log a cada kill; o
	-- proprio script ja usa pcall para isRewardBoss, entao vale o mesmo aqui.
	local okRace, raceId = pcall(monsterType.raceId, monsterType)
	if not okRace or not raceId then
		return
	end
	taskboard.onMonsterKilled(player, raceId, monster)
end

callback:register()
