-- Customizacao (servidor solo): CITY TELEPORTER
-- Item: 48197 "city teleport globe" (use o item ou digite !city / !cidade)
-- Abre uma janela com TODAS as cidades/towns do servidor, agrupadas por regiao;
-- ao escolher, teleporta para o TEMPLO da cidade.
-- Funciona EM COMBATE (sem checagem de CONDITION_INFIGHT) e NAO consome o item,
-- igual ao hunt_teleporter.lua (644/!hunt) e ao boss_teleporter.lua (48179/!boss).
--
-- FONTE DAS COORDENADAS: tabela `towns` do banco do servidor (posx/posy/posz =
-- getTemplePosition() de cada town). Foi lida direto do DB:
--   sudo docker exec otbr-db-1 mariadb -ucanary -pcanary canary -e "select id,name,posx,posy,posz from towns;"
-- e cada coordenada foi VALIDADA OFFLINE contra o mapa do servidor antes de
-- entrar aqui (tools/city_validate.py, mesmo metodo do boss_validate.py:
-- OTBM + appearances.dat + items.xml + otservbr-monster.xml).
-- Relatorio: docs/reference/cities/cities-report.tsv
--   RESULTADO (2026-12-11): 30/30 cidades ok no mapa (tile existe, tem ground,
--   sem parede, PZ de templo). Svargrond/Gray Beach aparecem como "water" no
--   validador por falso-positivo da lista de ids de agua (462 "wooden floor" e
--   ground "mud") - os dois tem ground andavel, sem parede e pz=True, entao a
--   coordenada do templo foi MANTIDA.
--   "Event Room" (1054,1040,7) do DB NAO tem tile neste mapa (fora do .otbm) e
--   ficou de fora da lista.
-- Confirmacao server-side: city_check.lua (!citycheck probe / !citycheck test).
local CITY_TELEPORT_ITEM_ID = 48197

-- Regioes (nivel 1) -> cidades (nivel 2). Coordenada = templo da cidade (DB).
local CITY_REGIONS = {
	{ name = "Mainland Central", cities = {
		{ "Ab'Dendriel", 32732, 31634, 7 },
		{ "Carlin", 32360, 31782, 7 },
		{ "Kazordoon", 32649, 31925, 11 },
		{ "Thais", 32369, 32241, 7 },
		{ "Venore", 32957, 32076, 7 },
	} },
	{ name = "Ilhas do norte e centro", cities = {
		{ "Bounac", 32424, 32445, 7 },
		{ "Edron", 33217, 31814, 8 },
		{ "Feyrist", 33490, 32221, 7 },
		{ "Gray Beach (Gray Island)", 33447, 31323, 9 },
		{ "Svargrond", 32212, 31132, 7 },
		{ "Yalahar", 32787, 31276, 7 },
	} },
	{ name = "Deserto e sul", cities = {
		{ "Ankrahmun", 33194, 32853, 8 },
		{ "Darashia", 33213, 32454, 1 },
		{ "Liberty Bay", 32317, 32826, 7 },
		{ "Port Hope", 32594, 32745, 7 },
	} },
	{ name = "Zao, Kilmaresh e Marapur", cities = {
		{ "Cobra Bastion", 33397, 32651, 7 },
		{ "Farmine", 33023, 31521, 11 },
		{ "Issavi", 33921, 31477, 5 },
		{ "Marapur", 33842, 32853, 7 },
		{ "Moonfall", 33797, 32755, 5 },
		{ "Silvertides", 33776, 32842, 7 },
	} },
	{ name = "Areas remotas / fim de jogo", cities = {
		{ "Candia", 33338, 32125, 7 },
		{ "Gnomprona", 33517, 32856, 14 },
		{ "Krailos", 33657, 31665, 8 },
		{ "Rathleton", 33594, 31899, 6 },
		{ "Roshamuul", 33513, 32363, 6 },
	} },
	{ name = "Iniciantes (Rookgaard / Dawnport)", cities = {
		{ "Dawnport", 32064, 31894, 6 },
		{ "Dawnport Tutorial", 32069, 31901, 6 },
		{ "Island of Destiny", 32091, 32027, 7 },
		{ "Rookgaard", 32097, 32219, 7 },
	} },
}

local function teleportToCity(player, cityLabel, position)
	player:teleportTo(position)
	position:sendMagicEffect(CONST_ME_TELEPORT)
	player:sendTextMessage(MESSAGE_EVENT_ADVANCE, string.format("Teleportado para: %s", cityLabel))
end

-- nivel 2: cidades da regiao escolhida
local function openCityRegion(player, regionIndex)
	local region = CITY_REGIONS[regionIndex]
	local window = ModalWindow({
		title = "City Teleporter",
		message = string.format("%s (%d cidades). Escolha a cidade:", region.name, #region.cities),
	})
	for _, city in ipairs(region.cities) do
		local cityName, x, y, z = city[1], city[2], city[3], city[4]
		window:addChoice(string.format("%s (templo %d,%d,%d)", cityName, x, y, z), function(choicePlayer, button)
			if button.name ~= "Select" then
				return true
			end
			teleportToCity(choicePlayer, cityName, Position(x, y, z))
			return true
		end)
	end
	window:addButton("Select")
	window:addButton("Back", function(backPlayer, button)
		if button.name ~= "Back" then
			return true
		end
		CustomSoloCityTeleporter_open(backPlayer)
		return true
	end)
	window:addButton("Close")
	window:setDefaultEnterButton(0)
	window:setDefaultEscapeButton(2)
	window:sendToPlayer(player)
end

-- nivel 1: regioes
function CustomSoloCityTeleporter_open(player)
	local window = ModalWindow({
		title = "City Teleporter",
		message = "Escolha a regiao:",
	})
	for index, region in ipairs(CITY_REGIONS) do
		window:addChoice(string.format("%s (%d)", region.name, #region.cities), function(choicePlayer, button)
			if button.name ~= "Select" then
				return true
			end
			openCityRegion(choicePlayer, index)
			return true
		end)
	end
	window:addButton("Select")
	window:addButton("Close")
	window:setDefaultEnterButton(0)
	window:setDefaultEscapeButton(1)
	window:sendToPlayer(player)
end

local cityTeleporter = Action()

function cityTeleporter.onUse(player, item, fromPosition, target, toPosition, isHotkey)
	CustomSoloCityTeleporter_open(player)
	return true
end

cityTeleporter:id(CITY_TELEPORT_ITEM_ID)
cityTeleporter:register()

-- !city / !cidade: mesmo efeito, sem precisar do item
local cityCommand = TalkAction("!city", "!cidade")

function cityCommand.onSay(player, words, param)
	CustomSoloCityTeleporter_open(player)
	return true
end

cityCommand:separator(" ")
cityCommand:groupType("normal")
cityCommand:register()

-- exportado para o script de validacao (city_check.lua)
function CustomSoloCityTeleporter_getRegions()
	return CITY_REGIONS
end
