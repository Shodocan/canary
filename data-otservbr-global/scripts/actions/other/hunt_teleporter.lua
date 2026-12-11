-- Customizacao task-9 (servidor solo): HUNT TELEPORTER
-- Item: 644 "torn piece of paper" (use o item ou digite !hunt)
-- Abre uma janela com as hunts por faixa de level; ao escolher, teleporta para a coordenada.
-- Funciona EM COMBATE (sem checagem) e NAO consome o item.
-- Fonte dos spots: /games/tibia/zerobot-linux/docs/reference/hunts/hunts-{1,2}.txt
-- COORDENADAS VALIDADAS server-side (task hunt-safe-spots, 2026-12-05):
--   script /canary/data-otservbr-global/scripts/actions/other/hunt_check.lua
--   relatorio /data/huntcheck/report.txt, lista /data/huntcheck/hunts-safe.txt
--   regra: tile andavel (sem parede/agua/teleporte/criatura) e sem monstros
--   (criaturas vivas + pontos de spawn) num raio de 5 tiles; se preciso,
--   desloca para o tile seguro mais proximo (mesmo z, ate 15; z+-1/2 quando
--   a coordenada original nao existe no mapa).
-- CORRECAO 2026-12-06 (task hunt-secret-library): as 3 entradas da Secret
--   Library apontavam TODAS para 33245,32127,8, que NAO e a library: e uma sala
--   de marmore sob o mar (z=7 acima = shallow water) com 2 teleportes de
--   Forgotten Knowledge (33246,32098/32107,8). A Secret Library real fica no
--   complexo sob Tiquanda (x 32400..32760, y 32500..32830, z 10..15) - os
--   monstros da hunt (Burning Book, Rage Squid, Icecold Book, Animated Feather,
--   Energetic Book, Brain Squid, Squid Warden, Guardian of Tales,
--   Energuardian of Tales, Knowledge Elemental) estao nos spawns do
--   world/otservbr-monster.xml em z=12..15. Coordenadas novas = as salas de
--   chegada dos portais de cada secao no andar z=10 (Fire: portal 32744,32744,10;
--   Energy: portal 32718,32744,10) e a escada da secao de gelo (Ice: 32563,32582,13;
--   o portal 32718,32768,10 cai numa sala-fechada de hub em 32480,32600,15).
local HUNT_CATEGORIES = {
	{ name = "Level 1-20", hunts = {
		{ "8 | Edron Goblin Cave (Edron) [Solo]", 33114, 31846, 7 },
		{ "8 | Larvas Ankrahmun (Ankrahmun) [Solo]", 33135, 32758, 7 },
		{ "8 | Rotworms Darashia (Darashia) [Solo]", 33304, 32366, 9 },
		{ "8 | Swamp Trolls (Port Hope) [Solo]", 32656, 32648, 7 },
		{ "8 | Swamp Trolls Venore (Venore) [Solo]", 32942, 32145, 7 },
		{ "8 | Venore Salamander Cave (Venore) [Solo]", 32925, 32134, 7 },
		{ "15 | Amazon Camp Venore (Venore) [Solo]", 32849, 31936, 7 },
		{ "15 | Edron Trolls / Goblins (Edron) [Solo]", 33129, 31773, 7 },
		{ "15 | Shadowthorn (Elves) (Venore) [Solo]", 33091, 32154, 7 },
		{ "20 | Chor (Lizards) (Port Hope (Tiquanda)) [Solo]", 32943, 32792, 7 },
		{ "20 | Kazordoon Dwarf Mines (Kazordoon) [Solo]", 32553, 31941, 7 },
		{ "20 | Nomad Cave (Ankrahmun (Deserto)) [Solo]", 33204, 32535, 7 },
		{ "20 | Port Hope Tarantulas (Port Hope) [Solo]", 32739, 32717, 7 },
	} },
	{ name = "Level 21-40", hunts = {
		{ "25 | Banuta Surface (Apes) (Port Hope) [Solo]", 32824, 32582, 7 },
		{ "25 | Cyclopolis (Edron) [Solo]", 33252, 31692, 7 },
		{ "30 | Darashia Minotaurs (Darashia) [Solo]", 33287, 32295, 7 },
		{ "30 | Forest Fury Camp (Carlin) [Solo]", 32458, 31702, 4 },
		{ "30 | Laguna Islands (Liberty Bay (Meriana)) [Solo]", 32333, 32607, 7 },
		{ "30 | Meriana Gargoyle Cave (Liberty Bay (Meriana)) [Solo]", 32314, 32567, 7 },
		{ "30 | Mintwallin (Thais (Subsolo)) [Solo]", 32410, 32141, 15 },
		{ "30 | Mistrock (Yalahar (NPC Maris)) [Solo]", 32658, 31291, 7 },
		{ "30 | Port Hope Coryms (Port Hope) [Solo]", 32640, 32828, 7 },
		{ "30 | Stonerefiners (Venore (Corym Mines)) [Solo]", 33035, 32011, 13 },
		{ "30 | Upper Spike (Kazordoon) [Solo]", 32303, 32359, 9 },
		{ "35 | Mutated Humans (Yalahar (Alchemist Quarter)) [Solo]", 32666, 31145, 7 },
		{ "35 | Yalahar Foreigner Quarter (Yalahar) [Solo]", 32805, 31270, 7 },
		{ "40 | Barbarian Camp (Svargrond (Krimhorn)) [Solo]", 32024, 31385, 7 },
		{ "40 | Chakoya Iceberg (Inukaya) (Svargrond (Nibelor)) [Solo]", 32407, 31067, 7 },
		{ "40 | Darashia Dragons (Darashia) [Solo]", 33279, 32276, 7 },
		{ "40 | Yalahar Dragons / Elves (Yalahar (Foreigner Quarter)) [Solo]", 32798, 31324, 11 },
	} },
	{ name = "Level 41-70", hunts = {
		{ "45 | Nargor Pirates (Liberty Bay (Meriana -> Nargor)) [Solo]", 32021, 32820, 7 },
		{ "45 | Old Fortress -1 (Bonebeasts) (Edron) [Solo]", 33300, 31532, 9 },
		{ "50 | Cults of Yalahar (Yalahar (Magician Quarter)) [Solo]", 32835, 31120, 7 },
		{ "50 | Dark Cathedral (Plains of Havoc) [Solo]", 32615, 32395, 8 },
		{ "50 | Krailos Surface / Bug Cave (Krailos) [Solo]", 33658, 31668, 7 },
		{ "50 | Lion's Rock (Darashia) [Solo]", 33137, 32351, 7 },
		{ "50 | Mother of Scarabs Lair (Ankrahmun) [Solo]", 33118, 32673, 7 },
		{ "50 | Mutated Tigers & Bog Raiders (Yalahar (Alchemist Quarter)) [Solo]", 32659, 31117, 7 },
		{ "50 | Orc Fortress (Venore (Ulderek's Rock)) [Solo]", 32937, 31778, 7 },
		{ "50 | Water Elementals (Port Hope) [Solo]", 32677, 32944, 7 },
		{ "60 | Muggy Plains (Farmine (Zao)) [Solo]", 33209, 31328, 7 },
		{ "60 | Peninsula Tomb (-3 / -4) (Ankrahmun) [Solo]", 33122, 32833, 7 },
		{ "60 | Svargrond Crystal Spiders (Svargrond (Nibelor)) [Solo]", 32350, 31034, 7 },
		{ "60 | Wyrms Liberty Bay (Liberty Bay) [Solo]", 32383, 32815, 7 },
		{ "60 | Yielothax (Farmine (Raging Mage Tower)) [Solo]", 32974, 31596, 9 },
		{ "60 | Yielothax (Farmine (Raging Mage Tower)) [Solo]", 32974, 31596, 9 },
		{ "70 | Carlin Cults (Carlin) [Solo]", 32347, 31727, 7 },
		{ "70 | Feyrist Surface (Feyrist) [Solo]", 33523, 32243, 7 },
		{ "70 | Krailos Nightmare Ruins (Krailos) [Solo]", 33598, 31609, 8 },
		{ "70 | Quara Hell (Calassa / Yalahar Sunken) (Yalahar (Sunken Quarter)) [Solo]", 32948, 31182, 8 },
	} },
	{ name = "Level 71-100", hunts = {
		{ "80 | Edron Werecreatures (Edron (Cormaya)) [Solo]", 33273, 31906, 8 },
		{ "80 | Exotic Cave (Issavi (Rascacoon)) [Solo]", 33913, 31457, 8 },
		{ "80 | Exotic Cave (Issavi (Rascacoon)) [Solo]", 33913, 31457, 8 },
		{ "80 | Feyrist Mini Rosha (Feyrist) [Solo]", 33556, 32296, 7 },
		{ "80 | Feyrist Surface (Feyrist) [Solo]", 33523, 32243, 7 },
		{ "80 | Issavi Surface (SD) (Issavi) [Solo]", 33858, 31481, 7 },
		{ "80 | Sea Serpents (Svargrond) [Solo]", 32204, 31094, 8 },
		{ "90 | Edron Vampire Crypt (Edron) [Solo]", 33260, 31767, 10 },
		{ "90 | Grimvale (-4) (Edron (Grimvale)) [Solo]", 33333, 31667, 11 },
		{ "90 | Old Fortress (-2 / -3 Heroes) (Edron) [Solo]", 33300, 31532, 9 },
		{ "90 | Oramond Minotaurs (East / South) (Rathleton) [Solo]", 33666, 31920, 7 },
		{ "100 | Edron Vampire Crypt (Edron) [Solo]", 33260, 31767, 10 },
		{ "100 | Fenrock Dragon Lords (Yalahar (NPC Maris -> Fenrock)) [Solo]", 32564, 31392, 7 },
		{ "100 | Grimvale (-4) (Edron (Grimvale)) [Solo]", 33333, 31667, 11 },
		{ "100 | Lizard City (Farmine (Razachai)) [Solo]", 33119, 31228, 7 },
		{ "100 | Okolnir (Frost Dragons) (Svargrond (Barco Buddel)) [Solo]", 32225, 31380, 7 },
		{ "100 | Ravenous Lava Lurkers (Kazordoon (Warzone)) [Solo]", 33807, 32143, 14 },
		{ "100 | Souleaters (Farmine (Zao)) [Solo]", 33093, 31458, 7 },
		{ "100 | Souleaters (Farmine (Zao)) [Solo]", 33093, 31458, 7 },
	} },
	{ name = "Level 101-150", hunts = {
		{ "120 | Deeplings Library (Fiehonja) (Gray Island) [Solo]", 33514, 31323, 7 },
		{ "120 | Oramond West (Rathleton) [Solo]", 33525, 31912, 7 },
		{ "120 | The Hive (Stage 2 / 3) (Gray Island) [Solo]", 33518, 31243, 7 },
		{ "130 | Barkless (Ab'Dendriel) [Solo]", 32688, 31679, 9 },
		{ "130 | Chosens (Temple of Equilibrium) (Farmine (Zao)) [Solo]", 33187, 31190, 7 },
		{ "130 | Oramond West (Quara Raid) (Rathleton) [Solo]", 33525, 31912, 7 },
		{ "130 | Yalahar Grim Reapers (Yalahar (Cemetery Quarter)) [Solo]", 32814, 31083, 8 },
		{ "150 | Drefia Grim Reapers (Darashia (Drefia)) [Solo]", 33015, 32416, 9 },
		{ "150 | Formorgar Mines (Svargrond) [Solo]", 32156, 31100, 7 },
		{ "150 | Glooth Bandits (Rathleton (Esgotos)) [Solo]", 33661, 31941, 11 },
		{ "150 | Gnomebase Warzone 1 / 2 / 3 (Kazordoon (Gnomebase)) [Solo]", 32999, 31954, 10 },
		{ "150 | Krailos Nightmare Ruins (Krailos) [Solo]", 33598, 31609, 8 },
		{ "150 | Mini Rosha / Nightmare Ruins (PT) (Roshamuul (Lower)) [PT]", 33547, 32553, 7 },
		{ "150 | Pirats (The Wreckoning) (Rascacoon) [Solo]", 33804, 31331, 7 },
		{ "150 | Pirats (The Wreckoning) (Rascacoon) [Solo]", 33804, 31331, 7 },
		{ "150 | Werehyaenas (Darashia) [Solo]", 33212, 32358, 7 },
	} },
	{ name = "Level 151-250", hunts = {
		{ "180 | Candia (Candy Carnival / Chocolate Mines) (Feyrist (Portal Candia)) [Solo]", 33548, 32234, 7 },
		{ "180 | Candia (Dessert Dungeons / Chocolate Mines) (Feyrist (Portal Candia)) [Solo]", 33469, 32191, 9 },
		{ "180 | Medusa Tower (Port Hope) [Solo]", 32860, 32805, 7 },
		{ "200 | Asura Palace (Port Hope) [Solo/PT]", 32933, 32671, 5 },
		{ "200 | Burster Spectres (Haunted Tomb) (Darashia) [Solo/PT]", 33289, 32310, 8 },
		{ "200 | Deeper Banuta (Port Hope) [Solo]", 32825, 32622, 11 },
		{ "200 | Deeper Banuta (-6 / -8) (Port Hope) [Solo]", 32825, 32622, 11 },
		{ "200 | Gazer Spectres (Haunted Temple) (Port Hope) [Solo/PT]", 32818, 32712, 8 },
		{ "200 | Glooth Tower (Rathleton) [Solo]", 33569, 31875, 7 },
		{ "200 | Inquisition (DT City / Hellgorak / Vats) (Edron (Henricus -> Portal)) [Solo/PT]", 33194, 31710, 7 },
		{ "200 | Oskayaat (Oskayaat) [Solo]", 33070, 32916, 7 },
		{ "200 | Oskayaat (Werecreatures) (Oskayaat (Barco Tiquanda)) [Solo]", 33070, 32916, 7 },
		{ "200 | PoI (Pits of Inferno) (Plains of Havoc) [Solo/PT]", 32786, 32253, 8 },
		{ "200 | Ripper Spectres (Haunted Cellar) (Plains of Havoc (Outlaw Camp)) [Solo/PT]", 32666, 32209, 8 },
		{ "200 | Werelions (Lion Sanctum) (Darashia) [Solo]", 33133, 32324, 12 },
		{ "250 | Asura Mirror (Port Hope) [Solo]", 32933, 32671, 5 },
		{ "250 | Bounac (Order of the Lion) (Edron (Barco Norte -> Bounac)) [Solo/PT]", 32411, 32486, 7 },
		{ "250 | Bounac (Usurpers) (Edron -> Bounac) [Solo/PT]", 32411, 32486, 7 },
		{ "250 | Buried Cathedral (-1 / -2 / -3) (Plains of Havoc (Subsolo Roshamuul)) [PT]", 33611, 32535, 13 },
		{ "250 | Carnivora's Rock (Port Hope) [Solo]", 32702, 32593, 7 },
		{ "250 | Carnivora's Rock (Port Hope) [Solo]", 32702, 32593, 7 },
		{ "250 | Draken Walls (Farmine (Razachai)) [Solo]", 33089, 31202, 7 },
		{ "250 | Flimsy Lost Souls (Port Hope / Venore) (Netherworld (Zarganash)) [Solo]", 33541, 31441, 8 },
		{ "250 | Issavi Surface (Issavi) [Solo]", 33858, 31481, 7 },
		{ "250 | Summer Court (Court of Summer) (Feyrist) [Solo/PT]", 33670, 32224, 7 },
		{ "250 | Winter Court (Court of Winter) (Tyrsung (Svargrond)) [Solo/PT]", 32355, 31250, 7 },
	} },
	{ name = "Level 251-500", hunts = {
		{ "300 | Marapur (Nagas & Turtles) (Marapur) [Solo]", 33763, 32769, 7 },
		{ "300 | Marapur Nagas (Temple of the Moon Goddess) (Marapur) [Solo]", 33763, 32769, 7 },
		{ "300 | Marapur Turtles (Great Pearl Fan Reef) (Marapur (Silvertides)) [Solo]", 33776, 32844, 6 },
		{ "300 | Nightmare Isles (Ankrahmun (Deserto)) [PT]", 33498, 32613, 8 },
		{ "300 | Oramond Catacombs (Wrath of Evil) (Rathleton) [Solo/PT]", 33635, 31895, 11 },
		{ "300 | Roshamuul Prison (-1 / -2 / -3) (Roshamuul) [PT]", 33538, 32381, 12 },
		{ "300 | Roshamuul West (Roshamuul) [Solo/PT]", 33524, 32479, 7 },
		{ "300 | Warzone 4 / 5 / 6 (Kazordoon (Gnomebase)) [Solo/PT]", 33807, 32143, 14 },
		{ "350 | Cobra Bastion (Ankrahmun) [Solo/PT]", 33388, 32655, 7 },
		{ "350 | Cobra Bastion (Ankrahmun) [Solo/PT]", 33388, 32655, 7 },
		{ "350 | Deathlings (Ancient Ancestorial Grounds) (Gray Island (Quirefang)) [Solo/PT]", 33573, 31382, 13 },
		{ "350 | Falcon Bastion (Edron -> Zao) [Solo/PT]", 33373, 31354, 7 },
		{ "350 | Falcon Bastion (Edron -> Zao (Barco)) [Solo/PT]", 33373, 31354, 7 },
		{ "350 | Kilmaresh Catacombs / Issavi Sewers (Issavi) [Solo/PT]", 33900, 31526, 7 },
		{ "400 | Ferumbras' Ascension (Plague Seal / Jugger Seal / DT Seal) (Darashia (Mazarius)) [PT]", 33275, 32393, 7 },
		{ "400 | Salt Caves (Bashmu) (Issavi (Kilmaresh)) [Solo/PT]", 33925, 31660, 8 },
		{ "400 | True Asuras (Port Hope (Asura Vaults)) [PT]", 32933, 32671, 5 },
		{ "450 | Bulltaur Lair (Plains of Havoc) [Solo/PT]", 32874, 32374, 8 },
		{ "450 | Bulltaur Lair (Plains of Havoc (Necromant House)) [Solo/PT]", 32874, 32374, 8 },
		{ "450 | Nimmersatt's Breeding Ground (Farmine (Zao)) [Solo/PT]", 33187, 31190, 7 },
		{ "450 | Nimmersatt's Breeding Ground (Farmine (Temple of Equilibrium)) [Solo/PT]", 33187, 31190, 7 },
		{ "500 | Ingol (Cormaya) [Solo/PT]", 33766, 32570, 7 },
		{ "500 | Ingol (-1 / -2 / -3 / Surface) (Cormaya (NPC Hawkhurst)) [Solo/PT]", 33766, 32570, 7 },
		{ "500 | Issavi Goannas (Kilmaresh Surface / Mountains) (Issavi (Kilmaresh)) [Solo/PT]", 33850, 31560, 7 },
		{ "500 | Podzilla Maw / Bottom (Edron/Venore (Barco)) [Solo/PT]", 33826, 31983, 6 },
		{ "500 | Podzilla Maw / Bottom (Edron/Venore (Barco)) [Solo/PT]", 33826, 31983, 6 },
		{ "500 | Secret Library (Energy Section) (Zathroth (Cormaya -> Dedoras)) [PT]", 32464, 32655, 12 },
		{ "500 | Secret Library (Fire Section) (Zathroth (Cormaya -> Dedoras)) [PT]", 32660, 32735, 12 },
		{ "500 | Secret Library (Ice Section) (Zathroth (Cormaya -> Dedoras)) [PT]", 32563, 32582, 13 },
	} },
	{ name = "Level 501-1000", hunts = {
		{ "600 | Azzilon Castle (Edron (Azzilon)) [Solo/PT]", 33834, 32353, 4 },
		{ "600 | Azzilon Castle (Térreo / Walls / Árvore) (Edron (Azzilon)) [Solo/PT]", 33834, 32353, 4 },
		{ "600 | Warzone 7 / 8 / 9 (Kazordoon (Gnomebase)) [Solo/PT]", 33807, 32143, 14 },
		{ "650 | Norcferatu Fortress (Norcferatu Dungeons) [Solo/PT]", 32926, 31451, 6 },
		{ "650 | Norcferatu Fortress / Dungeons (Norcferatu Dungeons) [Solo/PT]", 32926, 31451, 6 },
		{ "700 | Furious Crater (Soul War) (Zarganash (Soul War)) [PT]", 33861, 31865, 8 },
		{ "700 | Mirrored Nightmare (Soul War) (Zarganash (Soul War)) [PT]", 33919, 31020, 8 },
		{ "800 | Ebb and Flow (Zarganash (Soul War)) [PT]", 33916, 31076, 8 },
		{ "800 | Ebb and Flow (Soul War) (Zarganash (Soul War)) [PT]", 33916, 31076, 8 },
		{ "900 | Rotten Wasteland (Soul War) (Zarganash (Soul War)) [PT]", 33948, 31045, 11 },
		{ "1000 | Claustrophobic Inferno (Zarganash (Soul War)) [PT]", 34014, 31045, 11 },
		{ "1000 | Claustrophobic Inferno (Soul War) (Zarganash (Soul War)) [PT]", 34014, 31045, 11 },
		{ "1000 | Crystal Enigma (Gnomprona) (Marapur -> Gnomprona) [PT]", 33614, 32918, 14 },
	} },
	{ name = "Level 1001+", hunts = {
		{ "1200 | Monster Graveyard (Gnomprona) [PT]", 33614, 32918, 14 },
		{ "1200 | Monster Graveyard (Gnomprona) (Marapur -> Gnomprona) [PT]", 33614, 32918, 14 },
		{ "1500 | Jaded Roots (Rotten Blood) (Drefia (Hub Blood Vestibule)) [PT]", 34069, 32008, 14 },
		{ "1500 | Sparkling Pools (Gnomprona) (Marapur -> Gnomprona) [PT]", 33614, 32918, 14 },
		{ "1800 | Gloom Pillars (Rotten Blood) (Drefia (Hub Blood Vestibule)) [PT]", 34069, 32008, 14 },
		{ "1800 | Putrefactory (Rotten Blood) (Drefia (Hub Blood Vestibule)) [PT]", 34069, 32008, 14 },
		{ "2000 | Darklight Core (Rotten Blood com Taints) (Drefia (Hub Blood Vestibule)) [PT]", 34069, 32008, 14 },
	} },
}

local HUNT_TELEPORT_ITEM_ID = 644

local function teleportToHunt(player, huntName, position)
	player:teleportTo(position)
	position:sendMagicEffect(CONST_ME_TELEPORT)
	player:sendTextMessage(MESSAGE_EVENT_ADVANCE, string.format("Teleportado para: %s", huntName))
end

local function openHuntWindow(player, categoryIndex)
	local category = HUNT_CATEGORIES[categoryIndex]
	local window = ModalWindow({
		title = "Hunt Teleporter",
		message = string.format("%s (%d hunts). Escolha a hunt:", category.name, #category.hunts),
	})
	for _, hunt in ipairs(category.hunts) do
		local huntName, x, y, z = hunt[1], hunt[2], hunt[3], hunt[4]
		window:addChoice(huntName, function(choicePlayer, button)
			if button.name ~= "Select" then
				return true
			end
			teleportToHunt(choicePlayer, huntName, Position(x, y, z))
			return true
		end)
	end
	window:addButton("Select")
	window:addButton("Back", function(backPlayer, button)
		if button.name ~= "Back" then
			return true
		end
		CustomSoloHuntTeleporter_open(backPlayer)
		return true
	end)
	window:addButton("Close")
	window:setDefaultEnterButton(0)
	window:setDefaultEscapeButton(2)
	window:sendToPlayer(player)
end

function CustomSoloHuntTeleporter_open(player)
	local window = ModalWindow({
		title = "Hunt Teleporter",
		message = "Escolha a faixa de level:",
	})
	for index, cat in ipairs(HUNT_CATEGORIES) do
		window:addChoice(string.format("%s (%d)", cat.name, #cat.hunts), function(catPlayer, button)
			if button.name ~= "Select" then
				return true
			end
			openHuntWindow(catPlayer, index)
			return true
		end)
	end
	window:addButton("Select")
	window:addButton("Close")
	window:setDefaultEnterButton(0)
	window:setDefaultEscapeButton(1)
	window:sendToPlayer(player)
end

local huntTeleporter = Action()

function huntTeleporter.onUse(player, item, fromPosition, target, toPosition, isHotkey)
	CustomSoloHuntTeleporter_open(player)
	return true
end

huntTeleporter:id(HUNT_TELEPORT_ITEM_ID)
huntTeleporter:register()

-- !hunt: mesmo efeito, sem precisar do item
local huntCommand = TalkAction("!hunt")

function huntCommand.onSay(player, words, param)
	CustomSoloHuntTeleporter_open(player)
	return true
end

huntCommand:separator(" ")
huntCommand:groupType("normal")
huntCommand:register()

-- exportado para o script de validacao (hunt_check.lua)
function CustomSoloHuntTeleporter_getCategories()
	return HUNT_CATEGORIES
end
