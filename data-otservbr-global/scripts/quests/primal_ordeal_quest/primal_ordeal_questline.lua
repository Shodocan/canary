-- Primal Ordeal Quest (Gnomprona) - quest line, mission helpers and site mechanics.
--
-- Upstream Canary only ships the two boss levers (Magma Bubble / The Primal Menace),
-- the hazard system and the Fire-Fighter outfit reward. This file adds the quest line
-- (Gnominer / Gnomcruiter / Nagging Naga + quest log) and the mission mechanics of the
-- gnomish sites (Fairy Trails, Moss, Firefoot, GT-M-01, testing area).
--
-- Storages: Storage.Quest.U12_90.PrimalOrdeal.* (lib/core/storages.lua)
-- Quest log: lib/core/quests/catalog/052_primal_ordeal.lua
--
-- NOTE on ids: 39230 (charged flame) already has an Action from
-- scripts/quests/primal_ordeal_quest/magma_bubble_fight.lua (volcano fight). To avoid a
-- duplicate registration this file drives the resonance room with 39232 instead, which
-- upstream only uses in a MoveEvent.

PrimalOrdeal = PrimalOrdeal or {}

local PO = Storage.Quest.U12_90.PrimalOrdeal
PrimalOrdeal.Missions = PO.Missions
PrimalOrdeal.Progress = PO.Progress
PrimalOrdeal.Bosses = PO.Bosses

PrimalOrdeal.MISSION_ORDER = {
	"Enlist",
	"FairyTrails",
	"RaidersLostFlame",
	"NotCatchingFire",
	"HeatOfTheFight",
	"SnakesOnAPlain",
	"ResonatingTheStone",
	"Magmageddon",
	"PrimalMenace",
}

PrimalOrdeal.MISSION_HINT = {
	FairyTrails = "Buy a {candy lure} from Gnomfurry south of the steamboat and use it on the seven lazyfairies - three in the tunnels below the ore wagons, four in the hunting grounds above them.",
	RaidersLostFlame = "Take an ore wagon to excavation site Moss. Grab a charge at the primal flame on the far side of the room and carry it back to the gnomish device at the entrance. Three charges are needed.",
	NotCatchingFire = "Take an ore wagon to excavation site Firefoot. Walk over the smouldering tiles to the gnomish device at the far end - a tile that bursts into flames throws you back to the start.",
	HeatOfTheFight = "Take an ore wagon to site GT-M-01. Charge yourself at the gnomish device first, then shatter the three lesser magma crystals. The overheated ground burns you once your charges are gone.",
	SnakesOnAPlain = "Travel to Marapur and ask the Nagging Naga about the {artifact}, then report back to me.",
	ResonatingTheStone = "Take an ore wagon to the testing area. Pick up a charged flame from the glowing pile, use it on a cooled crystal, step onto the flame that appears and deposit the charge on the large crystal plate. Ten charges are needed.",
	Magmageddon = "Enter the volcano and defeat the Magma Bubble with your team. Every monster must be kept away from the gnomish crystallomancer.",
	PrimalMenace = "Ask Gnomadness for a hazard level and defeat The Primal Menace to raise your hazard cap.",
}

PrimalOrdeal.MISSION_GIVEN = {
	FairyTrails = "I need you to get some candy, that is how we pay the fairies. Then find the missing scouts and use the candy to remind them of their duty.",
	RaidersLostFlame = "A gnomish expedition lost a primal flame in the caves of Moss. Bring three charges of it back to the extraction device before the flame dies down.",
	NotCatchingFire = "The vents at Firefoot keep bursting into flames. Get to the gnomish device at the far end without being thrown back too often.",
	HeatOfTheFight = "Site GT-M-01 is overheating. Charge up at the gnomish device and shatter the three lesser magma crystals.",
	SnakesOnAPlain = "We need a naga artefact to stabilise the volcano. The Nagging Naga in Marapur should know more about it.",
	ResonatingTheStone = "Take a wagon to the testing area and help the resonating crew: ten charges have to be deposited on the large crystal plate.",
	Magmageddon = "The volcano is about to blow! Get in there and put the Magma Bubble down.",
	PrimalMenace = "Gnomadness will set you a hazard level now. Test yourself against The Primal Menace.",
}

PrimalOrdeal.MISSION_DONE = {
	Enlist = "So you are the conscript Gnomcruiter sent. Welcome to operation challenger!",
	FairyTrails = "The fairies are working again. Well done.",
	RaidersLostFlame = "Three charges delivered - the flame is secured.",
	NotCatchingFire = "You made it through the vents. Excellent.",
	HeatOfTheFight = "The crystals are shattered and GT-M-01 is stable again.",
	SnakesOnAPlain = "The naga artefact will do nicely. Thank you.",
	ResonatingTheStone = "The stone resonates again. Splendid work.",
	Magmageddon = "The Magma Bubble is no more! Gnomadness will unlock the hazard system for you.",
	PrimalMenace = "You bested The Primal Menace. Your hazard qualification has been raised.",
}

-- getStorageValue returns -1 for an unset storage; normalise it to 0
function PrimalOrdeal.progress(player, key)
	local value = player:getStorageValue(key)
	if not value or value < 0 then
		return 0
	end
	return value
end

function PrimalOrdeal.getMission(player, key)
	return PrimalOrdeal.progress(player, PO.Missions[key])
end

function PrimalOrdeal.setMission(player, key, value)
	player:setStorageValue(PO.Missions[key], value)
end

-- Returns the first mission that is not completed yet (0 = not started, 1 = in
-- progress, 2 = objective reached / report to Gnominer, 3 = completed).
function PrimalOrdeal.currentMission(player)
	for _, key in ipairs(PrimalOrdeal.MISSION_ORDER) do
		local value = PrimalOrdeal.getMission(player, key)
		if value < 3 then
			return key, value
		end
	end
	return nil
end

-- A mission is playable unless its objective was already reached and the player still
-- has to report back (value 2). This keeps the whole quest replayable on this solo
-- server, where the custom login helper completes every catalogued quest (value 3) as
-- soon as a character logs in.
function PrimalOrdeal.isInMission(player, key)
	return PrimalOrdeal.getMission(player, key) ~= 2
end

function PrimalOrdeal.completeObjective(player, key, message)
	if PrimalOrdeal.getMission(player, key) == 2 then
		return false
	end
	PrimalOrdeal.setMission(player, key, 2)
	if message then
		player:sendTextMessage(MESSAGE_EVENT_ADVANCE, message)
	end
	return true
end

PrimalOrdeal.MISSION_PROGRESS = {
	FairyTrails = function(player)
		return PrimalOrdeal.progress(player, PrimalOrdeal.Progress.FairiesPaid), 7
	end,
	RaidersLostFlame = function(player)
		return PrimalOrdeal.progress(player, PrimalOrdeal.Progress.MossCharges), 3
	end,
	HeatOfTheFight = function(player)
		return PrimalOrdeal.progress(player, PrimalOrdeal.Progress.HeatCrystals), 3
	end,
	ResonatingTheStone = function(player)
		return PrimalOrdeal.progress(player, PrimalOrdeal.Progress.ResonanceCharge), 10
	end,
}

function PrimalOrdeal.pendingMissions(player)
	local pending = {}
	for _, key in ipairs(PrimalOrdeal.MISSION_ORDER) do
		if PrimalOrdeal.getMission(player, key) ~= 2 then
			local counter = PrimalOrdeal.MISSION_PROGRESS[key]
			if counter then
				local current, total = counter(player)
				if current < total then
					table.insert(pending, key)
				end
			end
		end
	end
	return pending
end

function PrimalOrdeal.startQuest(player)
	if (player:getStorageValue(PO.QuestLine) or 0) < 1 then
		player:setStorageValue(PO.QuestLine, 1)
	end
	if PrimalOrdeal.getMission(player, "Enlist") < 1 then
		PrimalOrdeal.setMission(player, "Enlist", 1)
	end
end

function PrimalOrdeal.questStarted(player)
	return (player:getStorageValue(PO.QuestLine) or 0) >= 1
end

function PrimalOrdeal.requiredLevel()
	return 250
end

function PrimalOrdeal.setIcon(player, name, count)
	player:setIcon(name, CreatureIconCategory_Quests, CreatureIconQuests_GreenShield, count)
end

----------------------------------------------------------------------------
-- Items and fixed positions
----------------------------------------------------------------------------
local ITEM = {
	candyLure = 39536,
	lazyfairy = 39537,
	extractor = 39531,
	plate = 39532,
	flame = 39232,
	heatedCrystal = 39168,
	cooledCrystal = 39169,
	fireField = 2118,
	ashes = 2140,
}

local MOSS_DEVICE = Position(33662, 32976, 15)
local MOSS_FLAME = Position(33656, 32970, 15)

local HEAT_DEVICE = Position(33592, 32909, 15)
local HEAT_CRYSTALS = {
	Position(33586, 32903, 15),
	Position(33598, 32905, 15),
	Position(33592, 32915, 15),
}
local HEAT_ZONE = { from = Position(33582, 32899, 15), to = Position(33602, 32919, 15) }

local RES_PLATE = Position(33637, 32841, 15)
local RES_CRYSTALS = {
	Position(33635, 32841, 15),
	Position(33639, 32842, 15),
	Position(33637, 32843, 15),
}
local RES_SPAWNS = {
	Position(33633, 32841, 15),
	Position(33641, 32843, 15),
	Position(33634, 32844, 15),
}
local RES_ZONE = { from = Position(33630, 32837, 15), to = Position(33645, 32847, 15) }

local FIRE_FOOT_PATH = {
	Position(33563, 32861, 15),
	Position(33563, 32860, 15),
	Position(33562, 32859, 15),
	Position(33563, 32858, 15),
	Position(33563, 32857, 15),
}
local FIRE_FOOT_START = Position(33563, 32862, 15)
local FIRE_FOOT_GOAL = Position(33563, 32856, 15)

local FAIRY_INDEX = {
	["33596,32871,15"] = 1,
	["33634,32851,14"] = 2,
	["33661,32893,14"] = 3,
	["33682,32841,15"] = 4,
	["33706,32919,15"] = 5,
	["33776,32902,14"] = 6,
	["33562,32981,14"] = 7,
}

----------------------------------------------------------------------------
-- helpers
----------------------------------------------------------------------------
local function samePos(a, b)
	return a and b and a.x == b.x and a.y == b.y and a.z == b.z
end

local function posKey(position)
	return position.x .. "," .. position.y .. "," .. position.z
end

local function tileHasItem(position, itemId)
	local tile = Tile(position)
	return tile and tile:getItemById(itemId) ~= nil
end

local function tileItem(position, itemId)
	local tile = Tile(position)
	return tile and tile:getItemById(itemId) or nil
end

local function ensureItem(position, itemId)
	if not tileHasItem(position, itemId) then
		Game.createItem(itemId, 1, position)
	end
end

local function indexOfPosition(list, position)
	for i, pos in ipairs(list) do
		if samePos(pos, position) then
			return i
		end
	end
	return nil
end

local function inZone(position, zone)
	return position.x >= zone.from.x and position.x <= zone.to.x and position.y >= zone.from.y and position.y <= zone.to.y and position.z == zone.from.z
end

-- The item the player aimed at can be resolved by the server as the source (map item)
-- or as the target (inventory item used on a map item). Accept both.
local function aimedPositions(item, toPosition)
	return item and item:getPosition() or nil, toPosition
end

local function ensureMachinery()
	ensureItem(MOSS_DEVICE, ITEM.extractor)
	ensureItem(MOSS_FLAME, ITEM.flame)
	ensureItem(HEAT_DEVICE, ITEM.extractor)
	for _, pos in ipairs(HEAT_CRYSTALS) do
		if not tileHasItem(pos, ITEM.heatedCrystal) and not tileHasItem(pos, ITEM.cooledCrystal) then
			Game.createItem(ITEM.cooledCrystal, 1, pos)
		end
	end
	ensureItem(RES_PLATE, ITEM.plate)
	for _, pos in ipairs(RES_CRYSTALS) do
		if not tileHasItem(pos, ITEM.heatedCrystal) and not tileHasItem(pos, ITEM.cooledCrystal) then
			Game.createItem(ITEM.cooledCrystal, 1, pos)
		end
	end
	for _, pos in ipairs(FIRE_FOOT_PATH) do
		if not tileHasItem(pos, ITEM.fireField) and not tileHasItem(pos, ITEM.ashes) then
			Game.createItem(ITEM.ashes, 1, pos)
		end
	end
end

----------------------------------------------------------------------------
-- Mission 2: Fairy Trails!
----------------------------------------------------------------------------
local candyLure = Action()
function candyLure.onUse(player, item, fromPosition, target, toPosition, isHotkey)
	local index = FAIRY_INDEX[posKey(toPosition)]
	if not index or not tileHasItem(toPosition, ITEM.lazyfairy) then
		return false
	end

	if not PrimalOrdeal.questStarted(player) then
		player:sendTextMessage(MESSAGE_EVENT_ADVANCE, "The lazy fairy ignores you. Maybe you should enlist in the gnomish expedition first.")
		return true
	end

	local progress = PrimalOrdeal.Progress.Fairies
	if PrimalOrdeal.progress(player, progress[index]) >= 1 then
		player:sendTextMessage(MESSAGE_EVENT_ADVANCE, "This lazy fairy already had her share of candy.")
		return true
	end

	player:setStorageValue(progress[index], 1)
	local paid = PrimalOrdeal.progress(player, PrimalOrdeal.Progress.FairiesPaid) + 1
	player:setStorageValue(PrimalOrdeal.Progress.FairiesPaid, paid)

	toPosition:sendMagicEffect(CONST_ME_HEARTS)
	player:sendTextMessage(MESSAGE_EVENT_ADVANCE, string.format("You pay the lazy fairy with candy. She happily flutters back to work. (%d/7)", paid))

	if paid >= 7 then
		PrimalOrdeal.completeObjective(player, "FairyTrails", "All seven lazyfairies are working again. Report back to Gnominer.")
	end
	return true
end
candyLure:id(ITEM.candyLure)
candyLure:register()

----------------------------------------------------------------------------
-- Moss: primal flame (take charge) + extraction device (deposit)
----------------------------------------------------------------------------
local flame = Action()
function flame.onUse(player, item, fromPosition, target, toPosition, isHotkey)
	local itemPos, aimPos = aimedPositions(item, toPosition)

	-- resonating room: use the flame on a cooled crystal
	for i, pos in ipairs(RES_CRYSTALS) do
		if samePos(pos, itemPos) or samePos(pos, aimPos) then
			local crystalItem = tileItem(pos, ITEM.cooledCrystal) or tileItem(pos, ITEM.heatedCrystal)
			if not crystalItem then
				return false
			end
			if not PrimalOrdeal.isInMission(player, "ResonatingTheStone") then
				player:sendTextMessage(MESSAGE_EVENT_ADVANCE, "The crystal does not react. Ask Gnominer about the resonating crew.")
				return true
			end
			if crystalItem:getId() ~= ITEM.cooledCrystal then
				player:sendTextMessage(MESSAGE_EVENT_ADVANCE, "This crystal is currently resonating - wait for it to cool down.")
				return true
			end
			crystalItem:transform(ITEM.heatedCrystal)
			pos:sendMagicEffect(CONST_ME_FIREAREA)
			local fieldPos = Position(pos.x, pos.y - 1, pos.z)
			if Tile(fieldPos) and not tileHasItem(fieldPos, ITEM.flame) then
				Game.createItem(ITEM.flame, 1, fieldPos)
			elseif not tileHasItem(pos, ITEM.flame) then
				Game.createItem(ITEM.flame, 1, pos)
			end
			if item:getId() == ITEM.flame and item:getPosition().x ~= pos.x and item:getPosition().y ~= pos.y then
				-- flame taken from the inventory disappears
				item:remove()
			end
			player:sendTextMessage(MESSAGE_EVENT_ADVANCE, "The crystal flares up. Step onto the flame to absorb the charge.")
			return true
		end
	end

	-- moss: take a charge from the primal flame
	if samePos(MOSS_FLAME, itemPos) or samePos(MOSS_FLAME, aimPos) then
		if not PrimalOrdeal.isInMission(player, "RaidersLostFlame") then
			player:sendTextMessage(MESSAGE_EVENT_ADVANCE, "The primal flame does not react. Ask Gnominer about site Moss.")
			return true
		end
		if PrimalOrdeal.progress(player, PrimalOrdeal.Progress.MossCarrying) >= 1 then
			player:sendTextMessage(MESSAGE_EVENT_ADVANCE, "You are already carrying a primal charge. Bring it to the extraction device.")
			return true
		end
		player:setStorageValue(PrimalOrdeal.Progress.MossCarrying, 1)
		fromPosition:sendMagicEffect(CONST_ME_FIREAREA)
		player:sendTextMessage(MESSAGE_EVENT_ADVANCE, "You take a charge from the primal flame. Bring it to the extraction device.")
		return true
	end

	return false
end
flame:id(ITEM.flame)
flame:register()

local device = Action()
function device.onUse(player, item, fromPosition, target, toPosition, isHotkey)
	local itemPos, aimPos = aimedPositions(item, toPosition)

	-- moss: deposit a carried charge
	if samePos(MOSS_DEVICE, itemPos) or samePos(MOSS_DEVICE, aimPos) then
		if not PrimalOrdeal.isInMission(player, "RaidersLostFlame") then
			player:sendTextMessage(MESSAGE_EVENT_ADVANCE, "The device hums quietly. Ask Gnominer about site Moss.")
			return true
		end
		if PrimalOrdeal.progress(player, PrimalOrdeal.Progress.MossCarrying) < 1 then
			player:sendTextMessage(MESSAGE_EVENT_ADVANCE, "The device needs a charge. Fetch one from the primal flame.")
			return true
		end
		player:setStorageValue(PrimalOrdeal.Progress.MossCarrying, 0)
		local charges = PrimalOrdeal.progress(player, PrimalOrdeal.Progress.MossCharges) + 1
		player:setStorageValue(PrimalOrdeal.Progress.MossCharges, charges)
		fromPosition:sendMagicEffect(CONST_ME_ENERGYHIT)
		if charges >= 3 then
			PrimalOrdeal.completeObjective(player, "RaidersLostFlame", "The extraction device is fully charged. Report back to Gnominer.")
		else
			player:sendTextMessage(MESSAGE_EVENT_ADVANCE, string.format("Charge delivered. The device still needs %d more.", 3 - charges))
		end
		return true
	end

	-- GT-M-01: hand out protective charges
	if samePos(HEAT_DEVICE, itemPos) or samePos(HEAT_DEVICE, aimPos) then
		if not PrimalOrdeal.isInMission(player, "HeatOfTheFight") then
			player:sendTextMessage(MESSAGE_EVENT_ADVANCE, "The device hums quietly. Ask Gnominer about site GT-M-01.")
			return true
		end
		player:setStorageValue(PrimalOrdeal.Progress.HeatCharges, 30)
		PrimalOrdeal.setIcon(player, "primal-ordeal-heat", 30)
		player:sendTextMessage(MESSAGE_EVENT_ADVANCE, "The extraction device fills you with protective charges. The overheated ground will drain them.")
		return true
	end

	return false
end
device:id(ITEM.extractor)
device:register()

----------------------------------------------------------------------------
-- Crystals: shatter (GT-M-01) / charge with a flame (testing area)
----------------------------------------------------------------------------
local crystal = Action()
function crystal.onUse(player, item, fromPosition, target, toPosition, isHotkey)
	local itemPos, aimPos = aimedPositions(item, toPosition)
	local position = samePos(itemPos, aimPos) and itemPos or (aimPos or itemPos)
	local crystalItem = nil
	if target and target:isItem() and (target:getId() == ITEM.cooledCrystal or target:getId() == ITEM.heatedCrystal) then
		crystalItem = target
		position = target:getPosition()
	elseif item:getId() == ITEM.cooledCrystal or item:getId() == ITEM.heatedCrystal then
		crystalItem = item
		position = item:getPosition()
	end
	if not crystalItem or not position then
		return false
	end

	if indexOfPosition(HEAT_CRYSTALS, position) then
		if not PrimalOrdeal.isInMission(player, "HeatOfTheFight") then
			return false
		end
		if crystalItem:getId() ~= ITEM.cooledCrystal then
			player:sendTextMessage(MESSAGE_EVENT_ADVANCE, "This crystal is already shattered.")
			return true
		end
		crystalItem:transform(ITEM.heatedCrystal)
		position:sendMagicEffect(CONST_ME_HITBYFIRE)
		local destroyed = PrimalOrdeal.progress(player, PrimalOrdeal.Progress.HeatCrystals) + 1
		player:setStorageValue(PrimalOrdeal.Progress.HeatCrystals, destroyed)
		if destroyed >= 3 then
			PrimalOrdeal.completeObjective(player, "HeatOfTheFight", "The last lesser magma crystal shatters. Report back to Gnominer.")
		else
			player:sendTextMessage(MESSAGE_EVENT_ADVANCE, string.format("You shatter a lesser magma crystal. (%d/3)", destroyed))
		end
		return true
	end

	local index = indexOfPosition(RES_CRYSTALS, position)
	if index then
		if not PrimalOrdeal.isInMission(player, "ResonatingTheStone") then
			return false
		end
		if crystalItem:getId() ~= ITEM.cooledCrystal then
			player:sendTextMessage(MESSAGE_EVENT_ADVANCE, "This crystal is currently resonating - wait for it to cool down.")
			return true
		end
		crystalItem:transform(ITEM.heatedCrystal)
		position:sendMagicEffect(CONST_ME_FIREAREA)
		local fieldPos = Position(position.x, position.y - 1, position.z)
		if Tile(fieldPos) and not tileHasItem(fieldPos, ITEM.flame) then
			Game.createItem(ITEM.flame, 1, fieldPos)
		end
		player:sendTextMessage(MESSAGE_EVENT_ADVANCE, "The crystal flares up. Step onto the flame to absorb the charge.")
		return true
	end

	return false
end
crystal:id(ITEM.cooledCrystal)
crystal:register()

----------------------------------------------------------------------------
-- Large crystal plate: deposit resonance charges
----------------------------------------------------------------------------
local plate = Action()
function plate.onUse(player, item, fromPosition, target, toPosition, isHotkey)
	local itemPos, aimPos = aimedPositions(item, toPosition)
	if not samePos(RES_PLATE, itemPos) and not samePos(RES_PLATE, aimPos) then
		return false
	end
	if not PrimalOrdeal.isInMission(player, "ResonatingTheStone") then
		return false
	end
	local carried = PrimalOrdeal.progress(player, PrimalOrdeal.Progress.ResonanceCarrying)
	if carried < 1 then
		player:sendTextMessage(MESSAGE_EVENT_ADVANCE, "You have no charge to deposit. Absorb one from a flame first.")
		return true
	end
	player:setStorageValue(PrimalOrdeal.Progress.ResonanceCarrying, 0)
	player:removeIcon("primal-ordeal-resonance")
	local deposited = PrimalOrdeal.progress(player, PrimalOrdeal.Progress.ResonanceCharge) + carried
	player:setStorageValue(PrimalOrdeal.Progress.ResonanceCharge, deposited)
	fromPosition:sendMagicEffect(CONST_ME_ENERGYHIT)
	if deposited >= 10 then
		PrimalOrdeal.completeObjective(player, "ResonatingTheStone", "The large crystal plate resonates steadily. Report back to Gnominer.")
	else
		player:sendTextMessage(MESSAGE_EVENT_ADVANCE, string.format("Charge deposited. The plate still needs %d more.", 10 - deposited))
	end
	return true
end
plate:id(ITEM.plate)
plate:register()

----------------------------------------------------------------------------
-- Global think: machinery, vents, overheated ground, resonance
----------------------------------------------------------------------------
local think = GlobalEvent("primal.ordeal.sites")

local lastMachinery = 0
local lastSpawn = 0
local crystalHeat = {}

local function cycleFire()
	for _, pos in ipairs(FIRE_FOOT_PATH) do
		local tile = Tile(pos)
		if tile then
			local fire = tile:getItemById(ITEM.fireField)
			local ashes = tile:getItemById(ITEM.ashes)
			if fire and math.random(1, 100) <= 40 then
				fire:transform(ITEM.ashes)
			elseif ashes and math.random(1, 100) <= 40 then
				ashes:transform(ITEM.fireField)
			end
		end
	end
end

local function handleFirefoot(player)
	local position = player:getPosition()
	if position.z ~= 15 then
		return
	end
	if indexOfPosition(FIRE_FOOT_PATH, position) then
		if tileHasItem(position, ITEM.fireField) then
			player:teleportTo(FIRE_FOOT_START)
			FIRE_FOOT_START:sendMagicEffect(CONST_ME_FIREAREA)
			player:sendTextMessage(MESSAGE_EVENT_ADVANCE, "The vent bursts into flames and throws you back to the start.")
		end
		return
	end
	if samePos(FIRE_FOOT_GOAL, position) then
		if PrimalOrdeal.completeObjective(player, "NotCatchingFire", "You reached the far end of the vents. Report back to Gnominer.") then
			position:sendMagicEffect(CONST_ME_STUN)
		end
	end
end

local function handleHeat(player)
	local charges = PrimalOrdeal.progress(player, PrimalOrdeal.Progress.HeatCharges)
	if charges <= 0 or not inZone(player:getPosition(), HEAT_ZONE) then
		return
	end
	charges = charges - 1
	player:setStorageValue(PrimalOrdeal.Progress.HeatCharges, charges)
	if charges <= 0 then
		player:removeIcon("primal-ordeal-heat")
		player:sendTextMessage(MESSAGE_EVENT_ADVANCE, "Your protective charges are used up - the overheated ground starts to burn you!")
	else
		PrimalOrdeal.setIcon(player, "primal-ordeal-heat", charges)
	end
end

local function handleHeatDamage(player)
	local charges = PrimalOrdeal.progress(player, PrimalOrdeal.Progress.HeatCharges)
	if charges > 0 or not inZone(player:getPosition(), HEAT_ZONE) then
		return
	end
	if player:getHealth() <= 1 then
		return
	end
	local damage = math.max(1, math.floor(player:getMaxHealth() * 0.15))
	doTargetCombatHealth(0, player, COMBAT_FIREDAMAGE, -damage, -damage, CONST_ME_NONE)
end

local function handleResonance(player)
	local position = player:getPosition()
	if not inZone(position, RES_ZONE) then
		return
	end

	-- absorb a flame that was left by a charged crystal
	if tileHasItem(position, ITEM.flame) then
		local flameItem = tileItem(position, ITEM.flame)
		if flameItem then
			flameItem:remove()
			local carried = PrimalOrdeal.progress(player, PrimalOrdeal.Progress.ResonanceCarrying) + 1
			player:setStorageValue(PrimalOrdeal.Progress.ResonanceCarrying, carried)
			PrimalOrdeal.setIcon(player, "primal-ordeal-resonance", carried)
			position:sendMagicEffect(CONST_ME_MAGIC_BLUE)
			player:sendTextMessage(MESSAGE_EVENT_ADVANCE, string.format("You absorb the charge. Deposit it on the large crystal plate. (carrying %d)", carried))
		end
	end

	-- deposit by standing on the plate
	if samePos(RES_PLATE, position) and PrimalOrdeal.isInMission(player, "ResonatingTheStone") then
		local carried = PrimalOrdeal.progress(player, PrimalOrdeal.Progress.ResonanceCarrying)
		if carried > 0 then
			player:setStorageValue(PrimalOrdeal.Progress.ResonanceCarrying, 0)
			player:removeIcon("primal-ordeal-resonance")
			local deposited = PrimalOrdeal.progress(player, PrimalOrdeal.Progress.ResonanceCharge) + carried
			player:setStorageValue(PrimalOrdeal.Progress.ResonanceCharge, deposited)
			position:sendMagicEffect(CONST_ME_ENERGYHIT)
			if deposited >= 10 then
				PrimalOrdeal.completeObjective(player, "ResonatingTheStone", "The large crystal plate resonates steadily. Report back to Gnominer.")
			else
				player:sendTextMessage(MESSAGE_EVENT_ADVANCE, string.format("Charge deposited. The plate still needs %d more.", 10 - deposited))
			end
		end
	end
end

-- Step based triggers for the site machinery (the map items may not be flagged as
-- usable by the client, so walking onto them must work as well).
local function handleSites(player)
	local position = player:getPosition()

	-- Moss: take a charge at the flame, deposit it at the device
	if samePos(MOSS_FLAME, position) and PrimalOrdeal.isInMission(player, "RaidersLostFlame") then
		if PrimalOrdeal.progress(player, PrimalOrdeal.Progress.MossCarrying) < 1 then
			player:setStorageValue(PrimalOrdeal.Progress.MossCarrying, 1)
			position:sendMagicEffect(CONST_ME_FIREAREA)
			player:sendTextMessage(MESSAGE_EVENT_ADVANCE, "You take a charge from the primal flame. Bring it to the extraction device.")
		end
	end
	if samePos(MOSS_DEVICE, position) and PrimalOrdeal.isInMission(player, "RaidersLostFlame") then
		if PrimalOrdeal.progress(player, PrimalOrdeal.Progress.MossCarrying) >= 1 then
			player:setStorageValue(PrimalOrdeal.Progress.MossCarrying, 0)
			local charges = PrimalOrdeal.progress(player, PrimalOrdeal.Progress.MossCharges) + 1
			player:setStorageValue(PrimalOrdeal.Progress.MossCharges, charges)
			position:sendMagicEffect(CONST_ME_ENERGYHIT)
			if charges >= 3 then
				PrimalOrdeal.completeObjective(player, "RaidersLostFlame", "The extraction device is fully charged. Report back to Gnominer.")
			else
				player:sendTextMessage(MESSAGE_EVENT_ADVANCE, string.format("Charge delivered. The device still needs %d more.", 3 - charges))
			end
		end
	end

	-- GT-M-01: recharge and shatter the crystals
	if samePos(HEAT_DEVICE, position) and PrimalOrdeal.isInMission(player, "HeatOfTheFight") then
		if PrimalOrdeal.progress(player, PrimalOrdeal.Progress.HeatCharges) <= 0 then
			player:setStorageValue(PrimalOrdeal.Progress.HeatCharges, 30)
			PrimalOrdeal.setIcon(player, "primal-ordeal-heat", 30)
			player:sendTextMessage(MESSAGE_EVENT_ADVANCE, "The extraction device fills you with protective charges. The overheated ground will drain them.")
		end
	end
	if indexOfPosition(HEAT_CRYSTALS, position) and PrimalOrdeal.isInMission(player, "HeatOfTheFight") then
		local crystalItem = tileItem(position, ITEM.cooledCrystal)
		if crystalItem then
			crystalItem:transform(ITEM.heatedCrystal)
			position:sendMagicEffect(CONST_ME_HITBYFIRE)
			local destroyed = PrimalOrdeal.progress(player, PrimalOrdeal.Progress.HeatCrystals) + 1
			player:setStorageValue(PrimalOrdeal.Progress.HeatCrystals, destroyed)
			if destroyed >= 3 then
				PrimalOrdeal.completeObjective(player, "HeatOfTheFight", "The last lesser magma crystal shatters. Report back to Gnominer.")
			else
				player:sendTextMessage(MESSAGE_EVENT_ADVANCE, string.format("You shatter a lesser magma crystal. (%d/3)", destroyed))
			end
		end
	end
end

local function handleFlamePickup(player)
	local position = player:getPosition()
	if not inZone(position, RES_ZONE) then
		return
	end
	local flameItem = tileItem(position, ITEM.flame)
	if not flameItem then
		return
	end
	-- a flame on a spawn pile is picked up, a flame left by a crystal is absorbed
	if indexOfPosition(RES_SPAWNS, position) then
		flameItem:remove()
		player:addItem(ITEM.flame, 1)
		player:sendTextMessage(MESSAGE_EVENT_ADVANCE, "You pick up a charged flame. Use it on a cooled crystal.")
	end
end

local function coolCrystals(now)
	for i, pos in ipairs(RES_CRYSTALS) do
		local heated = tileItem(pos, ITEM.heatedCrystal)
		if heated then
			crystalHeat[i] = crystalHeat[i] or now
			if now - crystalHeat[i] >= 12 then
				heated:transform(ITEM.cooledCrystal)
				crystalHeat[i] = nil
			end
		else
			crystalHeat[i] = nil
		end
	end
end

function think.onThink(interval, lastExecution)
	local now = os.time()
	if now - lastMachinery >= 10 then
		lastMachinery = now
		ensureMachinery()
	end
	if now - lastSpawn >= 20 then
		lastSpawn = now
		for _, pos in ipairs(RES_SPAWNS) do
			if not tileHasItem(pos, ITEM.flame) then
				Game.createItem(ITEM.flame, 1, pos)
			end
		end
	end
	cycleFire()
	coolCrystals(now)
	for _, player in ipairs(Game.getPlayers()) do
		handleFirefoot(player)
		handleHeat(player)
		handleFlamePickup(player)
		handleResonance(player)
		handleSites(player)
	end
	return true
end

think:interval(1000)
think:register()

local heatDamage = GlobalEvent("primal.ordeal.overheated")
function heatDamage.onThink(interval, lastExecution)
	for _, player in ipairs(Game.getPlayers()) do
		handleHeatDamage(player)
	end
	return true
end
heatDamage:interval(1000)
heatDamage:register()
