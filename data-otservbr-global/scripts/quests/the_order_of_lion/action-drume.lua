local config = {
	lionPosition = {
		Position(32444, 32512, 7),
		Position(32449, 32516, 7),
		Position(32444, 32520, 7),
	},
	usurperPosition = {
		Position(32450, 32520, 7),
		Position(32444, 32516, 7),
		Position(32448, 32512, 7),
	},
	firstPlayerPosition = Position(32457, 32508, 6),
	centerPosition = Position(32439, 32523, 7), -- Center Room
	exitPosition = Position(32453, 32503, 7), -- Exit Position
	newPosition = Position(32453, 32510, 7),
	rangeX = 22,
	rangeY = 16,
	timeToKill = 20, -- time in minutes to remove the player

	-- ================= CUSTOM (11/12/2026) - PEDIDO DO USUARIO =================
	-- "os outros monstros que aparecem nao devem spawnar, deixe apenas ele".
	-- onlyDrume = true -> NAO cria os 3 Lion Commander nem os 3 Usurper Commander
	--   (cada um deles cria 5 summons no onSpawn = 36 monstros na sala) e cria o
	--   Drume direto.  O Drume NAO tem spawn no mapa (otservbr-monster.xml): no
	--   datapack original ele so' nascia no creatureevent-commander_kills.lua, na
	--   morte do 3o Usurper Commander.
	-- onlyDrume = false -> comportamento original do datapack (comandantes+squads).
	onlyDrume = true,
	-- No Tibia oficial Kesar nasce junto com o Drume (imortal, fica parado e
	-- serve de blocker).  O usuario pediu "apenas ele", entao fica desligado.
	spawnKesar = false,
	drumePosition = Position(32444, 32516, 7), -- mesma posicao do creatureevent original
	kesarPosition = Position(32444, 32515, 7),
	-- Com a sala so' com o Drume nao existe mais o caminho "morreram os 3 Lion
	-- Commander" que tirava o player da sala: quem encerra a luta e' a morte do
	-- Drume.  Espera N segundos (para o cadaver/loot) e depois limpa e teleporta.
	timeToExitAfterKill = 10,
	-- ===========================================================================
}

local currentEvent = nil

local function clearRoomDrume(centerPosition, rangeX, rangeY, message)
	local spectators, spectator = Game.getSpectators(centerPosition, false, false, rangeX, rangeX, rangeY, rangeY)
	for i = 1, #spectators do
		spectator = spectators[i]
		if spectator:isMonster() then
			spectator:remove()
		end
		if spectator:isPlayer() then
			spectator:teleportTo(config.exitPosition)
			spectator:sendTextMessage(MESSAGE_EVENT_ADVANCE, message or "Your time is over.")
		end
	end
	if resetGlobalStorage and Game.getStorageValue(resetGlobalStorage) == 1 then
		Game.setStorageValue(resetGlobalStorage, -1)
	end
	currentEvent = nil
end

-- Fim da luta pelo lado BOM: o Drume morreu.
local function endSkirmishDrume()
	clearRoomDrume(config.centerPosition, config.rangeX, config.rangeY,
		string.format("You defeated Drume! You are teleported out of the battlefield (in %d seconds).", config.timeToExitAfterKill))
end

local drumeSkirmishDeath = CreatureEvent("DrumeSkirmishDeath")
function drumeSkirmishDeath.onPrepareDeath(creature)
	if currentEvent then
		stopEvent(currentEvent)
		currentEvent = nil
		addEvent(endSkirmishDrume, config.timeToExitAfterKill * 1000)
	end
	return true
end
drumeSkirmishDeath:register()

local drumeAction = Action()
function drumeAction.onUse(player, item, fromPosition, target, toPosition, isHotkey)
	if player:getPosition() ~= config.firstPlayerPosition then
		return false
	end

	local spectators = Game.getSpectators(config.centerPosition, false, true, config.rangeX, config.rangeX, config.rangeY, config.rangeY)
	if #spectators ~= 0 then
		player:sendCancelMessage("There's someone already in the skirmish.")
		player:getPosition():sendMagicEffect(CONST_ME_POFF)
		return true
	end

	local tempPos, tempTile, tempCreature
	local players = {}
	for x = config.firstPlayerPosition.x, config.firstPlayerPosition.x + 4 do
		tempPos = Position(x, config.firstPlayerPosition.y, config.firstPlayerPosition.z)
		tempTile = Tile(tempPos)
		if tempTile then
			tempCreature = tempTile:getTopCreature()
			if tempCreature and tempCreature:isPlayer() then
				table.insert(players, tempCreature)
			end
		end
	end
	if #players == 0 then
		return false
	end
	for _, pi in pairs(players) do
		if not pi:canFightBoss("Drume") then
			player:sendCancelMessage("Someone of your team has already fought in the skirmish in the last 10h.")
			player:getPosition():sendMagicEffect(CONST_ME_POFF)
			return true
		end
	end
	local spectators = Game.getSpectators(config.centerPosition, false, false, config.rangeX, config.rangeX, config.rangeY, config.rangeY)
	for _, creature in pairs(spectators) do
		if creature:isMonster() then
			creature:remove()
		end
	end
	local totalLion = 0
	local totalUsurper = 0
	local tempMonster
	if config.onlyDrume then
		-- SALA SO' COM O DRUME (pedido do usuario, 11/12/2026)
		if not Game.createMonster("Drume", config.drumePosition, false, true) then
			player:sendCancelMessage("There was an error, contact an admin.")
			player:getPosition():sendMagicEffect(CONST_ME_POFF)
			return true
		end
		if config.spawnKesar then
			Game.createMonster("Kesar", config.kesarPosition, false, true)
		end
	else
		for _, pos in pairs(config.lionPosition) do
			tempMonster = Game.createMonster("Lion Commander", pos)
			if not tempMonster then
				player:sendCancelMessage("There was an error, contact an admin.")
				player:getPosition():sendMagicEffect(CONST_ME_POFF)
				return true
			end
			totalLion = totalLion + 1
		end
		for _, pos in pairs(config.usurperPosition) do
			tempMonster = Game.createMonster("Usurper Commander", pos)
			if not tempMonster then
				player:sendCancelMessage("There was an error, contact an admin.")
				player:getPosition():sendMagicEffect(CONST_ME_POFF)
				return true
			end
			totalUsurper = totalUsurper + 1
		end
	end
	for _, pi in pairs(players) do
		pi:setBossCooldown("Drume", os.time() + (configManager.getNumber(configKeys.BOSS_DEFAULT_TIME_TO_FIGHT_AGAIN)))
		pi:teleportTo(config.newPosition)
		pi:sendTextMessage(MESSAGE_EVENT_ADVANCE, "You have " .. config.timeToKill .. " minutes to defeat Drume.")
	end
	if currentEvent then
		stopEvent(currentEvent)
	end
	currentEvent = addEvent(clearRoomDrume, config.timeToKill * 60 * 1000, config.centerPosition, config.rangeX, config.rangeY, "Your time is over.")
	config.newPosition:sendMagicEffect(CONST_ME_TELEPORT)
	toPosition:sendMagicEffect(CONST_ME_POFF)
	Game.setStorageValue(GlobalStorage.TheOrderOfTheLion.Drume.TotalLionCommanders, totalLion)
	Game.setStorageValue(GlobalStorage.TheOrderOfTheLion.Drume.TotalUsurperCommanders, totalUsurper)
	return true
end

drumeAction:aid(59601)
drumeAction:register()
