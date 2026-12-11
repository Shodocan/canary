-- Customizacao (servidor solo): BOSS TELEPORTER POR FAIXA DE LEVEL
-- Item: 48179 "boss teleport crystal" (use o item ou digite !boss)
-- Substitui o boss_teleporter.lua antigo (item 16167, 241 bosses numa lista plana
-- de 12 categorias por quest) por uma lista ORGANIZADA POR FAIXA DE LEVEL, no
-- mesmo padrao do hunt_teleporter.lua: 2 niveis (faixa -> boss), botao Back.
-- Fonte da lista: lista_completa_de_bosses_do_tibia_por_level.md (pedido do
-- usuario, 2026-12-07) - 5 faixas, 61 bosses + 2 portais (Soul War hub e
-- Rotten Blood vestibule).
-- Cada escolha mostra "Level | Nome | Quest" e teleporta para a coordenada de
-- ENTRADA/teleporte/alavanca da lista.
--
-- COORDENADAS VALIDADAS (2026-12-07) contra o mapa do servidor:
--   harness offline tools/boss_validate.py (OTBM + appearances.dat + items.xml +
--   otservbr-monster.xml): tile existe, tem ground, nao e parede (unpass), nao e
--   tile de teleporte, nao e agua/lava/swamp, sem spawn de monstro no raio 5.
--   Relatorio: docs/reference/bosses/bosses-report.tsv (63 linhas).
--   13 coordenadas corrigidas para o tile andavel mais proximo (desloc. max 11).
--   11 bosses (6 Goshnar's + 5 Rotten Blood) NAO tem as coordenadas da lista
--   neste mapa (a area de Soul War/Rotten Blood do datapack fica em outro lugar);
--   usam as coordenadas validadas das areas equivalentes (ver README).
--   Confirmacao server-side: script boss_check2.lua (!bosscheck / cmd.txt).
--
-- CRITERIO (2026-12-11, rodada da lista honesta): o tp aponta para o PONTO UTIL
--   = o tile onde o jogador consegue AGIR (a playerPosition da alavanca da quest
--   / a entrada da sala), nunca o portal da dimensao nem a "area de cacada" a
--   centenas de tiles de distancia.  O rotulo diz a area/alavanca que diferencia a entrada
--   ("... | Rotten Blood (alavanca x,y,z)").  Na faixa 500-800+ isso resolveu as
--   6 entradas DUPLICADAS: os 5 Rotten Blood apontavam todos para o vestibulo
--   (34069,32008,14) e "Goshnar's Megalomania" repetia a coordenada do portal do
--   hub (33571,31528,10) — agora cada um aponta para a alavanca da propria luta.
--   Drume (o caso citado pelo usuario): o tp ia para 32438,32512,7 (spawn de
--   Usurper Knight) e a `action-drume.lua` exige estar em 32457,32508,6.
--   As coordenadas abaixo sao a playerPosition a 1 tile da alavanca; TODAS
--   validadas por `!bosscheck probe` (ground/nao solido/nao teleporte) e pelo
--   `!bosscheck test 63` (63/63 match=YES) depois do restart.
--   Na MESMA rodada o agente da faixa 200-250 moveu 13 entradas da faixa dele
--   (antessala/exit do Grave Danger, sala vazia do Heart of Destruction, fora do
--   andar da alavanca do Ahau/Timira) para a playerPosition da alavanca do
--   `actions_<boss>.lua` dele — mesmo criterio; a lista abaixo e o TSV estao
--   identicos (bosses-list.tsv).
local BOSS_TELEPORT_ITEM_ID = 48179

local BOSS_RANGES = {
	{ name = "Level 80-150", bosses = {
		{ "80 | Kroazur | Threatened Dreams", 33619, 32305, 9 },
		{ "100 | Bloodback | Grimvale (Edron)", 33176, 31679, 9 },
		{ "100 | Darkfang | Grimvale (Edron)", 33056, 31888, 9 },
		{ "100 | Sharpclaw | Grimvale (Edron)", 33125, 31998, 9 },
		{ "100 | Shadowpelt | Grimvale (Cormaya)", 33390, 32116, 9 },
		{ "100 | Black Vixen | Grimvale (Cormaya)", 33447, 32031, 9 },
		{ "150 | Deathstrike | Bigfoot (Warzone 1)", 33090, 31901, 10 },
		{ "150 | Gnomevil | Bigfoot (Warzone 2)", 33103, 31955, 11 },
		{ "150 | Abyssador | Bigfoot (Warzone 3)", 33081, 31905, 12 },
		{ "150 | Lady Tenebris | Forgotten Knowledge (Death)", 32912, 31600, 14 },
		{ "150 | Lloyd | Forgotten Knowledge (Energy)", 32759, 32873, 14 },
		{ "150 | The Enraged Thorn Knight | Forgotten Knowledge (Earth)", 32657, 32882, 14 },
		{ "150 | Soul of Dragonking Zyrtarch | Forgotten Knowledge (Fire)", 33391, 31183, 10 },
		{ "150 | Melting Frozen Horror | Forgotten Knowledge (Ice)", 32302, 31093, 14 },
		{ "150 | The Time Guardian | Forgotten Knowledge (Holy)", 33010, 31665, 14 },
	} },
	{ name = "Level 200-250", bosses = {
		{ "200 | Urmahlullu the Weakened | Kilmaresh", 33920, 31623, 8 },
		{ "200 | Faceless Bane | Dream Courts (alavanca 33637,32562,13)", 33638, 32562, 13 },
		{ "250 | Scarlett Etzel | Order of the Cobra (alavanca 33395,32660,6)", 33395, 32661, 6 },
		{ "250 | Grand Master Oberon | Order of the Falcon (alavanca 33365,31343,9)", 33364, 31344, 9 },
		{ "250 | Drume | Order of the Lion (alavanca 32456,32508,6)", 32457, 32508, 6 },
		{ "250 | Timira the Many-Headed | Within the Tides (alavanca 33810,32702,8)", 33809, 32702, 8 },
		{ "250 | Ahau | Galthen (Iksupan) (alavanca 34038,31714,10)", 34037, 31714, 10 },
		{ "250 | Count Vlarkorth | Grave Danger (Edron) (alavanca 33454,31413,13)", 33455, 31413, 13 },
		{ "250 | Lord Azaram | Grave Danger (Ghostlands) (alavanca 33421,31493,13)", 33422, 31493, 13 },
		{ "250 | Earl Osam | Grave Danger (Cormaya) (alavanca 33515,31444,13)", 33516, 31444, 13 },
		{ "250 | Sir Baeloc | Grave Danger (Darashia) (alavanca 33423,31413,13)", 33424, 31413, 13 },
		{ "250 | Sir Nictros | Grave Danger (Darashia) (alavanca 33423,31413,13)", 33424, 31413, 13 },
		{ "250 | Duke Krule | Grave Danger (Thais) (alavanca 33454,31493,13)", 33455, 31493, 13 },
		{ "250 | Anomaly | Heart of Destruction (alavanca 32245,31244,14)", 32245, 31245, 14 },
		{ "250 | Rupture | Heart of Destruction (alavanca 32309,31247,14)", 32309, 31248, 14 },
		{ "250 | Realityquake | Heart of Destruction (alavanca 32182,31243,14)", 32182, 31244, 14 },
		{ "250 | Eradicator | Heart of Destruction (alavanca 32334,31283,14)", 32334, 31284, 14 },
		{ "250 | Outburst | Heart of Destruction (alavanca 32207,31283,14)", 32207, 31285, 14 },
	} },
	{ name = "Level 300-400", bosses = {
		{ "300 | King Zelos | Grave Danger (5 mini)", 33485, 31545, 13 },
		{ "300 | Ratmiral Blackwhiskers | A Pirate's Tail", 33892, 31197, 7 },
		{ "300 | Mitmah Vanguard | Galthen (Undercity)", 34062, 31439, 11 },
		{ "400 | The Brainstealer | Too Hot (Warzone 9)", 32532, 31118, 15 },
		{ "400 | Magma Bubble | Primal Ordeal (Gnomprona)", 33669, 32931, 15 },
		{ "400 | Mazzinor | Secret Library (Energy)", 32720, 32770, 10 },
		{ "400 | Lokathmor | Secret Library (Earth)", 32720, 32746, 10 },
		{ "400 | Ghulosh | Secret Library (Ice)", 32748, 32720, 10 },
		{ "400 | Gorzindel | Secret Library (Fire)", 32687, 32720, 10 },
	} },
	{ name = "Level 450+", bosses = {
		{ "450 | Plagirath | Ferumbras (Verminor)", 33229, 31500, 13 },
		{ "450 | Mazoran | Ferumbras (Infernatil)", 33593, 32644, 14 },
		{ "450 | Ragiaz | Ferumbras (Ashfalor)", 33456, 32356, 13 },
		{ "450 | Razzagorn | Ferumbras (Tafariel)", 33386, 32455, 14 },
		{ "450 | Shulgrax | Ferumbras (Apocalypse)", 33434, 32785, 13 },
		{ "450 | Tarbaz | Ferumbras (Pumin)", 33418, 32849, 11 },
		{ "450 | Zamulosh | Ferumbras (Bazir)", 33680, 32741, 11 },
		{ "450 | Ascending Ferumbras | Ferumbras (7 selos)", 33270, 31477, 14 },
	} },
	{ name = "Level 500-800+", bosses = {
		{ "500 | Goshnar's Malice | Soul War (alavanca 33678,31599,14)", 33679, 31599, 14 },
		{ "500 | Goshnar's Hatred | Soul War (alavanca 33772,31601,14)", 33773, 31601, 14 },
		{ "500 | Goshnar's Spite | Soul War (alavanca 33773,31634,14)", 33774, 31634, 14 },
		{ "500 | Goshnar's Cruelty | Soul War (alavanca 33853,31854,6)", 33854, 31854, 6 },
		{ "500 | Goshnar's Greed | Soul War (alavanca 33775,31665,14)", 33776, 31665, 14 },
		{ "500 | Goshnar's Megalomania | Soul War (alavanca 33675,31634,14)", 33676, 31634, 14 },
		{ "700 | Murcion | Rotten Blood (alavanca 32979,32365,15)", 32978, 32365, 15 },
		{ "700 | Vemiath | Rotten Blood (alavanca 33079,32333,15)", 33078, 32333, 15 },
		{ "700 | Chagorz | Rotten Blood (alavanca 33079,32367,15)", 33078, 32367, 15 },
		{ "700 | Ichgahal | Rotten Blood (alavanca 32979,32333,15)", 32978, 32333, 15 },
		{ "700 | Bakragore | Rotten Blood (alavanca 33079,32398,15)", 33078, 32398, 15 },
		{ "500 | Portal: Soul War hub (Zarganash) | Soul War (portal)", 33571, 31528, 10 },
		{ "700 | Portal: Rotten Blood vestibule (Drefia) | Rotten Blood (portal)", 32970, 32398, 9 },
	} },
}

local function teleportToBoss(player, bossLabel, position)
	player:teleportTo(position)
	position:sendMagicEffect(CONST_ME_TELEPORT)
	player:sendTextMessage(MESSAGE_EVENT_ADVANCE, string.format("Teleportado para: %s", bossLabel))
end

-- nivel 2: lista de bosses da faixa escolhida
local function openBossRange(player, rangeIndex)
	local range = BOSS_RANGES[rangeIndex]
	local window = ModalWindow({
		title = "Boss Teleporter",
		message = string.format("%s (%d bosses). Escolha o boss:", range.name, #range.bosses),
	})
	for _, boss in ipairs(range.bosses) do
		local label, x, y, z = boss[1], boss[2], boss[3], boss[4]
		window:addChoice(label, function(choicePlayer, button)
			if button.name ~= "Select" then
				return true
			end
			teleportToBoss(choicePlayer, label, Position(x, y, z))
			return true
		end)
	end
	window:addButton("Select")
	window:addButton("Back", function(backPlayer, button)
		if button.name ~= "Back" then
			return true
		end
		CustomSoloBossTeleporter_open(backPlayer)
		return true
	end)
	window:addButton("Close")
	window:setDefaultEnterButton(0)
	window:setDefaultEscapeButton(2)
	window:sendToPlayer(player)
end

-- nivel 1: faixas de level
function CustomSoloBossTeleporter_open(player)
	local window = ModalWindow({
		title = "Boss Teleporter",
		message = "Escolha a faixa de level:",
	})
	for index, range in ipairs(BOSS_RANGES) do
		window:addChoice(string.format("%s (%d)", range.name, #range.bosses), function(choicePlayer, button)
			if button.name ~= "Select" then
				return true
			end
			openBossRange(choicePlayer, index)
			return true
		end)
	end
	window:addButton("Select")
	window:addButton("Close")
	window:setDefaultEnterButton(0)
	window:setDefaultEscapeButton(1)
	window:sendToPlayer(player)
end

local bossTeleporter = Action()

function bossTeleporter.onUse(player, item, fromPosition, target, toPosition, isHotkey)
	CustomSoloBossTeleporter_open(player)
	return true
end

bossTeleporter:id(BOSS_TELEPORT_ITEM_ID)
bossTeleporter:register()

-- !boss: mesmo efeito, sem precisar do item
local bossCommand = TalkAction("!boss")

function bossCommand.onSay(player, words, param)
	CustomSoloBossTeleporter_open(player)
	return true
end

bossCommand:separator(" ")
bossCommand:groupType("normal")
bossCommand:register()

-- exportado para o script de validacao (boss_check2.lua)
function CustomSoloBossTeleporter_getRanges()
	return BOSS_RANGES
end
