-- Customizacao task-9 (servidor solo): comandos de chat
if not CustomSolo then
	dofile(DATA_DIRECTORY .. "/scripts/lib/custom_solo_helpers.lua")
end

-- !promote -> promove a vocacao (requer premium e level 20)
local promoteCmd = TalkAction("!promote")

function promoteCmd.onSay(player, words, param)
	local vocation = player:getVocation()
	if not vocation then
		return true
	end
	if player:isPromoted() then
		player:sendTextMessage(MESSAGE_EVENT_ADVANCE, "Voce ja esta promovido.")
		return true
	end
	if player:getLevel() < 20 then
		player:sendTextMessage(MESSAGE_EVENT_ADVANCE, "Precisa de level 20 para ser promovido.")
		return true
	end
	if not player:isPremium() then
		player:sendTextMessage(MESSAGE_EVENT_ADVANCE, "Precisa de premium account para ser promovido (fale com o admin).")
		return true
	end
	local promotion = vocation:getPromotion()
	if not promotion then
		player:sendTextMessage(MESSAGE_EVENT_ADVANCE, "Sua vocacao nao tem promocao.")
		return true
	end
	player:setVocation(promotion)
	player:kv():set("promoted", true)
	player:sendTextMessage(MESSAGE_EVENT_ADVANCE, "Voce foi promovido para " .. player:getVocation():getName() .. "!")
	player:getPosition():sendMagicEffect(CONST_ME_MAGIC_GREEN)
	return true
end

promoteCmd:separator(" ")
promoteCmd:groupType("normal")
promoteCmd:register()

-- !temple -> teleporta para o temple da cidade do personagem
local templeCmd = TalkAction("!temple")

function templeCmd.onSay(player, words, param)
	local town = player:getTown()
	if not town then
		return true
	end
	local position = town:getTemplePosition()
	player:teleportTo(position)
	position:sendMagicEffect(CONST_ME_TELEPORT)
	player:sendTextMessage(MESSAGE_EVENT_ADVANCE, "Voce foi teleportado para o temple de " .. town:getName() .. ".")
	return true
end

templeCmd:separator(" ")
templeCmd:groupType("normal")
templeCmd:register()

-- !quests -> reaplica quests/acessos (util se alguma quest resetar)
local questsCmd = TalkAction("!quests")

function questsCmd.onSay(player, words, param)
	local touched = CustomSolo.completeQuests(player)
	player:sendTextMessage(MESSAGE_EVENT_ADVANCE,
		string.format("Quests/acessos aplicados (%d storage(s) ajustado(s)).", touched))
	return true
end

questsCmd:separator(" ")
questsCmd:groupType("normal")
questsCmd:register()

-- !spells -> reaprende as spells da vocacao e LISTA a lista do datapack
local spellsCmd = TalkAction("!spells")

function spellsCmd.onSay(player, words, param)
	local learned, learnedNames = CustomSolo.learnAllSpells(player)
	if learned > 0 then
		player:sendTextMessage(MESSAGE_EVENT_ADVANCE,
			string.format("Spells: %d nova(s) aprendida(s): %s", learned, table.concat(learnedNames, ", ")))
	else
		player:sendTextMessage(MESSAGE_EVENT_ADVANCE,
			"Spells: nenhuma faltando (todas as spells da vocacao ja estao aprendidas).")
	end
	for _, line in ipairs(CustomSolo.buildSpellReport(player)) do
		player:sendTextMessage(MESSAGE_EVENT_ADVANCE, line)
	end
	return true
end

spellsCmd:separator(" ")
spellsCmd:groupType("normal")
spellsCmd:register()

-- !autoloot: implementado em data/scripts/talkactions/player/auto_loot.lua (override)

-- !spawn <monstro> [quantidade] -> spawna monstros ao redor do jogador (testes; servidor solo)
local spawnCmd = TalkAction("!spawn")

function spawnCmd.onSay(player, words, param)
	local text = (param or ""):trim()
	if text == "" then
		player:sendTextMessage(MESSAGE_EVENT_ADVANCE, "Uso: !spawn <monstro> [quantidade]  (ex.: !spawn Rat 3)")
		return true
	end
	local parts = text:split(" ")
	local monsterName = parts[1]
	local count = tonumber(parts[2]) or 1
	if count < 1 then count = 1 end
	if count > 10 then count = 10 end
	local base = player:getPosition()
	local offsets = {
		{ 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 }, { 1, 1 },
		{ -1, -1 }, { 1, -1 }, { -1, 1 }, { 2, 0 }, { -2, 0 },
	}
	local spawned = 0
	for i = 1, count do
		local off = offsets[i] or { 0, 0 }
		local position = Position(base.x + off[1], base.y + off[2], base.z)
		if Game.createMonster(monsterName, position, false, true) then
			spawned = spawned + 1
		end
	end
	player:sendTextMessage(MESSAGE_EVENT_ADVANCE,
		string.format("Spawn: %d/%d '%s'.", spawned, count, monsterName))
	return true
end

spawnCmd:separator(" ")
spawnCmd:groupType("normal")
spawnCmd:register()
