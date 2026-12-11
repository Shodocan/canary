-- CUSTOM (2026-12-07): reward das HUNTING TASKS nativas (Task Hunting, C++) x20.
--
-- POR QUE UM WATCHER: o reward da hunting task e calculado e pago 100% em C++
--   src/io/ioprey.cpp  initializeTaskHuntOptions()  -> firstReward/secondReward
--   src/io/ioprey.cpp  parseTaskHuntingAction()     -> PreyTaskAction_Claim
--                                                     player->addTaskHuntingPoints(reward)
-- e nao existe hook Lua no claim. O servidor roda o binario da imagem
-- (ghcr.io/opentibiabr/canary:latest, /usr/bin/canary 3.6.1) e recompilar o
-- canary nesta VM (4 vCPU / 3 GB) nao era viavel, entao o x20 e aplicado
-- observando o saldo de task points (player:getTaskHuntingPoints()) e creditando
-- a diferenca: sempre que o saldo sobe por uma hunting task, credita
-- (delta * (MULTIPLIER - 1)) -> total 20x. O saldo e o mesmo contador que o
-- cliente mostra ("Hunting Task points"); a MENSAGEM do claim (enviada pelo C++)
-- continua mostrando o valor base.
--
-- O Task Board custom tambem usa este mesmo contador (player:addTaskHuntingPoints).
-- Esses ganhos NAO sao de hunting task e sao marcados pelo Task Board em
-- _G.CustomTaskPointsExternal[playerId] (api.markExternalTaskPoints), que este
-- watcher consome e desconta do delta antes de multiplicar.
--
-- Ajustar o multiplicador: mudar MULTIPLIER abaixo (2 = dobro, 20 = x20).
-- Aplicado por: custom-cashshop71 (ver RELATORIO-CUSTOM.md §4).
local MULTIPLIER = 20

-- Saldo conhecido por player: { [playerId] = { guid = <guid>, points = <n> } }
local baseline = {}

local function getExternalRegistry()
	local external = rawget(_G, "CustomTaskPointsExternal")
	if type(external) ~= "table" then
		external = {}
		_G.CustomTaskPointsExternal = external
	end
	return external
end

local function playerKey(player)
	local guid = type(player.getGuid) == "function" and player:getGuid() or nil
	if guid and guid ~= 0 then
		return guid
	end
	return nil
end

local function syncPlayer(player, external)
	local playerId = player:getId()
	local key = playerKey(player) or ("id:" .. tostring(playerId))
	local current = math.max(0, math.floor(tonumber(player:getTaskHuntingPoints()) or 0))
	local known = baseline[key]
	if not known then
		-- primeira vez que vemos este player (login/relog/boot): so registra
		-- o saldo atual, sem creditar nada retroativamente.
		baseline[key] = { points = current }
		return 0
	end

	local delta = current - known.points
	if delta < 0 then
		-- gastou pontos (shop do Task Board / reroll): so ressincroniza.
		known.points = current
		return 0
	end
	if delta == 0 then
		return 0
	end

	-- desconta o que o Task Board creditou por conta propria.
	local pending = math.max(0, math.floor(tonumber(external[playerId]) or 0))
	if pending > 0 then
		local consumed = math.min(pending, delta)
		external[playerId] = pending - consumed
		if external[playerId] <= 0 then
			external[playerId] = nil
		end
		delta = delta - consumed
	end

	local credited = 0
	if delta > 0 then
		credited = delta * (MULTIPLIER - 1)
		if credited > 0 then
			player:addTaskHuntingPoints(credited)
		end
	end
	known.points = current + credited
	return credited
end

local huntingTaskReward = GlobalEvent("CustomHuntingTaskReward")

function huntingTaskReward.onThink(interval, lastExecution)
	local external = getExternalRegistry()
	local players = Game.getPlayers()
	if type(players) ~= "table" then
		return true
	end
	for _, player in pairs(players) do
		local ok, err = pcall(syncPlayer, player, external)
		if not ok then
			logger.error("[huntingtask-x20] falha ao sincronizar player: {}", tostring(err))
		end
	end
	return true
end

-- 200 ms: o claim e instantaneo e o cliente redesenha o saldo logo depois.
huntingTaskReward:interval(200)
huntingTaskReward:register()
