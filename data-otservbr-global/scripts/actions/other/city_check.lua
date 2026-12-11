-- Customizacao (servidor solo): validacao do CITY TELEPORTER (!citycheck)
-- Valida a lista do city_teleporter.lua DENTRO do servidor:
--   !citycheck          -> resumo (regioes x cidades, total)
--   !citycheck list     -> lista todas as cidades com a coordenada
--   !citycheck probe    -> para cada cidade: tile existe? tem ground? e agua/lava?
--                          (le o mapa via Tile/getGround; nao teleporta)
--   !citycheck test     -> teleporta para CADA cidade e compara a posicao do
--                          jogador com a coordenada da lista; imprime MATCH/FAIL
--                          e o placar final (N/N).
local CITYCHECK_BATCH = 8

local function forEachCity(fn)
	local total = 0
	for ri, region in ipairs(CustomSoloCityTeleporter_getRegions()) do
		for ci, city in ipairs(region.cities) do
			total = total + 1
			fn(total, region.name, ri, ci, city[1], city[2], city[3], city[4])
		end
	end
	return total
end

local WATER_KEYS = { "water", "lava", "swamp", "mud" }

local function groundIsLiquid(ground)
	local name = ground:getName():lower()
	for _, k in ipairs(WATER_KEYS) do
		if name:find(k, 1, true) then
			return name
		end
	end
	return nil
end

local cityCheck = TalkAction("!citycheck")

function cityCheck.onSay(player, words, param)
	local mode = (param or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
	if mode == "" then
		mode = "summary"
	end

	if mode == "summary" then
		local regions = CustomSoloCityTeleporter_getRegions()
		local total = forEachCity(function() end)
		player:sendTextMessage(MESSAGE_EVENT_ADVANCE, string.format(
			"[citycheck] %d regioes, %d cidades. Use: !citycheck list | probe | test", #regions, total))
		return true
	end

	if mode == "list" then
		local total = forEachCity(function(i, region, ri, ci, name, x, y, z)
			player:sendTextMessage(MESSAGE_EVENT_ADVANCE,
				string.format("[citycheck] %02d %s | %s (%d,%d,%d)", i, region, name, x, y, z))
		end)
		player:sendTextMessage(MESSAGE_EVENT_ADVANCE, string.format("[citycheck] total=%d", total))
		return true
	end

	if mode == "probe" then
		local bad, total = 0, 0
		local total2 = forEachCity(function(i, region, ri, ci, name, x, y, z)
			total = total + 1
			local pos = Position(x, y, z)
			local tile = Tile(pos)
			local status
			if not tile then
				status = "no_tile"
			else
				local ground = tile:getGround()
				if not ground then
					status = "no_ground"
				else
					local liquid = groundIsLiquid(ground)
					status = liquid and ("liquid:" .. liquid) or ("ok ground=" .. ground:getId())
				end
			end
			if not status:find("^ok") then
				bad = bad + 1
				player:sendTextMessage(MESSAGE_EVENT_ADVANCE,
					string.format("[citycheck] FAIL %s (%d,%d,%d) -> %s", name, x, y, z, status))
			end
		end)
		player:sendTextMessage(MESSAGE_EVENT_ADVANCE, string.format(
			"[citycheck probe] %d/%d tiles ok (%d problemas)", total2 - bad, total2, bad))
		return true
	end

	if mode == "test" then
		local ok, fail, total = 0, 0, 0
		forEachCity(function(i, region, ri, ci, name, x, y, z)
			total = total + 1
			local expected = Position(x, y, z)
			player:teleportTo(expected)
			expected:sendMagicEffect(CONST_ME_TELEPORT)
			local got = player:getPosition()
			if got.x == x and got.y == y and got.z == z then
				ok = ok + 1
			else
				fail = fail + 1
				player:sendTextMessage(MESSAGE_EVENT_ADVANCE, string.format(
					"[citycheck] FAIL %s esperado %d,%d,%d obtido %d,%d,%d", name, x, y, z, got.x, got.y, got.z))
			end
		end)
		player:sendTextMessage(MESSAGE_EVENT_ADVANCE, string.format(
			"[citycheck test] match=%s %d/%d (fail=%d)", fail == 0 and "YES" or "NO", ok, total, fail))
		return true
	end

	player:sendTextMessage(MESSAGE_EVENT_ADVANCE, "[citycheck] use: list | probe | test")
	return true
end

cityCheck:separator(" ")
cityCheck:groupType("normal")
cityCheck:register()
