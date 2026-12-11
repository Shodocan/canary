--[[
	boss_check2.lua - validacao SERVER-SIDE do novo BOSS TELEPORTER (por faixa de level)
	----------------------------------------------------------------------------
	Instalado em: /canary/data-otservbr-global/scripts/actions/other/boss_check2.lua
	(copia versionada em docs/reference/bosses/boss_check2.lua do repo zerobot-linux)

	Le a lista APLICADA no boss_teleporter.lua (CustomSoloBossTeleporter_getRanges)
	e, para cada entrada:
	  1. checa o tile no mapa do servidor: existe? tem ground? e andavel
	     (TILESTATE_BLOCKSOLID)? nao e tile de teleporte? nao e agua?
	     tem criatura em cima?
	  2. conta monstros vivos num raio de 5 (Game.getSpectators)
	  3. checa se o NOME do boss existe como MonsterType no datapack
	  4. escreve /data/bosscheck2/report.txt + summary.txt

	Comandos (talkaction god): !bosscheck | !bosscheck probe X,Y,Z |
	  !bosscheck test [N] (teleporta o GM pela lista e confere o pouso) |
	  !bosscheck names
	Runner por arquivo (sem cliente): escreva /data/bosscheck2/cmd.txt com
	  check | names | probe X,Y,Z | test [N]  -> resposta em cmd.out
]]

local CHECK_DIR = "/data/bosscheck2/"
local REPORT_FILE = CHECK_DIR .. "report.txt"
local SUMMARY_FILE = CHECK_DIR .. "summary.txt"
local TEST_FILE = CHECK_DIR .. "teleport-test.txt"
local CMD_FILE = CHECK_DIR .. "cmd.txt"
local CMD_OUT = CHECK_DIR .. "cmd.out"
local MONSTER_RADIUS = 5

local WATER_GROUND_IDS = {
	[1] = true, [2] = true, [459] = true, [460] = true, [461] = true, [462] = true,
	[622] = true, [4608] = true, [4609] = true, [4610] = true, [4611] = true,
	[4612] = true, [4613] = true, [4614] = true, [8670] = true, [8671] = true,
	[727] = true, [728] = true, [729] = true, [730] = true, [2144] = true,
}

local function readFile(path)
	local fh = io.open(path, "r")
	if not fh then return nil end
	local content = fh:read("*a")
	fh:close()
	return content
end

local function writeFile(path, content)
	local fh = io.open(path, "w")
	if not fh then
		print("[bosscheck2] ERRO: nao consegui escrever " .. path)
		return false
	end
	fh:write(content)
	fh:close()
	return true
end

local function isWaterGround(ground)
	if not ground then return false end
	if WATER_GROUND_IDS[ground:getId()] then return true end
	local ok, name = pcall(function() return ground:getName() end)
	if ok and name then
		local lowered = string.lower(name)
		if string.find(lowered, "water", 1, true) or string.find(lowered, "sea", 1, true)
			or string.find(lowered, "lava", 1, true) or string.find(lowered, "swamp", 1, true) then
			return true
		end
	end
	return false
end

local function isMonster(creature)
	local ok, result = pcall(function() return creature:isMonster() end)
	return ok and result == true
end

local function tileStatus(x, y, z, actorName)
	local tile = Tile(x, y, z)
	if not tile then return "no_tile", nil, nil end
	local ground = tile:getGround()
	if not ground then return "no_ground", tile, nil end
	if tile:hasFlag(TILESTATE_BLOCKSOLID) then return "wall", tile, ground end
	if tile:hasFlag(TILESTATE_TELEPORT) then return "teleport", tile, ground end
	if isWaterGround(ground) then return "water", tile, ground end
	local creatures = tile:getCreatures()
	if creatures then
		for _, creature in ipairs(creatures) do
			if actorName == nil or creature:getName() ~= actorName then
				return "creature", tile, ground
			end
		end
	end
	return "ok", tile, ground
end

local function monstersNear(x, y, z, actorName)
	local spectators = Game.getSpectators(Position(x, y, z), false, false,
		MONSTER_RADIUS, MONSTER_RADIUS, MONSTER_RADIUS, MONSTER_RADIUS)
	local names, count = {}, 0
	if spectators then
		for _, creature in ipairs(spectators) do
			if isMonster(creature) and (actorName == nil or creature:getName() ~= actorName) then
				count = count + 1
				if #names < 6 then
					names[#names + 1] = creature:getName()
				end
			end
		end
	end
	return count, names
end

-- lista aplicada no teleporter: { range, level, name, quest, x, y, z }
local function loadApplied()
	if not CustomSoloBossTeleporter_getRanges then
		return nil, "boss_teleporter.lua nao expoe CustomSoloBossTeleporter_getRanges()"
	end
	local ranges = CustomSoloBossTeleporter_getRanges()
	local flat = {}
	for _, range in ipairs(ranges) do
		for _, boss in ipairs(range.bosses) do
			local label, x, y, z = boss[1], boss[2], boss[3], boss[4]
			local level, name, quest = label:match("^(%d+) %| (.-) %| (.-)$")
			flat[#flat + 1] = {
				range = range.name, label = label, level = level or "?",
				name = name or label, quest = quest or "?", x = x, y = y, z = z,
			}
		end
	end
	return flat
end

local function checkMonsterType(name)
	if name:find("^Portal:") then
		return "portal"
	end
	if type(MonsterType) ~= "function" then
		return "unknown"
	end
	local ok, mtype = pcall(MonsterType, name)
	if not ok or mtype == nil then
		return "missing"
	end
	return "ok"
end

local function runValidation(actor)
	local actorName = actor and actor:getName() or nil
	local flat, err = loadApplied()
	if not flat then
		return nil, err
	end
	local report = {}
	report[#report + 1] = string.format("# bosscheck2 %s | entradas=%d | raio_monstros=%d",
		os.date("%Y-%m-%d %H:%M:%S"), #flat, MONSTER_RADIUS)
	report[#report + 1] = "idx\trange\tlevel\tboss\tcoord\tstatus\tground\tground_name\tcreat_r5\tmonster_type"

	local counts = {}
	local bad, missingTypes, withMobs = {}, {}, {}
	local ranges = {}
	for index, boss in ipairs(flat) do
		local status, tile, ground = tileStatus(boss.x, boss.y, boss.z, actorName)
		local nCreat, names = monstersNear(boss.x, boss.y, boss.z, actorName)
		if status == "ok" and nCreat > 0 then
			status = "monsters"
			withMobs[#withMobs + 1] = string.format("%s (%d,%d,%d) r5=%d [%s]", boss.name, boss.x, boss.y, boss.z, nCreat, table.concat(names, ", "))
		end
		counts[status] = (counts[status] or 0) + 1
		if status ~= "ok" then
			bad[#bad + 1] = string.format("%s (%d,%d,%d) status=%s", boss.name, boss.x, boss.y, boss.z, status)
		end
		local mtype = checkMonsterType(boss.name)
		if mtype == "missing" then
			missingTypes[#missingTypes + 1] = boss.name
		end
		ranges[boss.range] = (ranges[boss.range] or 0) + 1
		local groundName = "-"
		if ground then
			local ok, nm = pcall(function() return ground:getName() end)
			groundName = ok and tostring(nm) or "-"
		end
		report[#report + 1] = table.concat({
			index, boss.range, boss.level, boss.name,
			string.format("%d,%d,%d", boss.x, boss.y, boss.z),
			status,
			ground and tostring(ground:getId()) or "-",
			groundName,
			nCreat, mtype,
		}, "\t")
	end
	writeFile(REPORT_FILE, table.concat(report, "\n") .. "\n")

	local summary = {}
	local function add(line)
		summary[#summary + 1] = line
		print("[bosscheck2] " .. line)
	end
	add(string.format("entradas: %d | faixas: %d", #flat, (function() local n = 0 for _ in pairs(ranges) do n = n + 1 end return n end)()))
	local keys = {}
	for k in pairs(ranges) do keys[#keys + 1] = k end
	table.sort(keys)
	for _, k in ipairs(keys) do
		add(string.format("  %s: %d", k, ranges[k]))
	end
	local statusKeys = {}
	for k in pairs(counts) do statusKeys[#statusKeys + 1] = k end
	table.sort(statusKeys)
	local parts = {}
	for _, k in ipairs(statusKeys) do parts[#parts + 1] = k .. "=" .. counts[k] end
	add("status: " .. table.concat(parts, " "))
	local nPortal, nOkType, nUnknown = 0, 0, 0
	for _, b in ipairs(flat) do
		local st = checkMonsterType(b.name)
		if st == "portal" then
			nPortal = nPortal + 1
		elseif st == "ok" then
			nOkType = nOkType + 1
		elseif st == "unknown" then
			nUnknown = nUnknown + 1
		end
	end
	add(string.format("monster_type: ok=%d portal=%d missing=%d unknown=%d", nOkType, nPortal, #missingTypes, nUnknown))
	if #missingTypes > 0 then
		add("SEM MONSTER NO DATAPACK: " .. table.concat(missingTypes, ", "))
	end
	for _, line in ipairs(bad) do add("  PROBLEMA: " .. line) end
	for _, line in ipairs(withMobs) do add("  monstros r5: " .. line) end
	writeFile(SUMMARY_FILE, table.concat(summary, "\n") .. "\n")
	logger.info("[bosscheck2] relatorio em {} ({} entradas, {} problemas)", REPORT_FILE, #flat, #bad)
	return #flat, #bad, #missingTypes
end

local function runNames(actor)
	local flat, err = loadApplied()
	if not flat then return nil, err end
	local okList, missing = {}, {}
	for _, boss in ipairs(flat) do
		local st = checkMonsterType(boss.name)
		if st == "missing" then
			missing[#missing + 1] = boss.name
		else
			okList[#okList + 1] = boss.name .. (st == "portal" and " (portal)" or "")
		end
	end
	local lines = {}
	lines[#lines + 1] = string.format("# bosscheck2 names %s", os.date("%Y-%m-%d %H:%M:%S"))
	lines[#lines + 1] = string.format("existem: %d | faltando: %d", #okList, #missing)
	for _, n in ipairs(missing) do lines[#lines + 1] = "MISSING: " .. n end
	writeFile(CHECK_DIR .. "names.txt", table.concat(lines, "\n") .. "\n")
	for _, l in ipairs(lines) do print("[bosscheck2] " .. l) end
	return #okList, #missing
end

local function checkLanding(actor, expected)
	local pos = actor:getPosition()
	local tile = Tile(pos.x, pos.y, pos.z)
	local lines = {}
	lines[#lines + 1] = string.format("pos=%d,%d,%d expected=%d,%d,%d match=%s",
		pos.x, pos.y, pos.z, expected.x, expected.y, expected.z,
		(pos.x == expected.x and pos.y == expected.y and pos.z == expected.z) and "YES" or "NO")
	if not tile then
		lines[#lines + 1] = "tile=NO_TILE"
		return lines, "no_tile"
	end
	local ground = tile:getGround()
	lines[#lines + 1] = string.format("tile_ground=%s", ground and tostring(ground:getId()) or "none")
	lines[#lines + 1] = string.format("tile_solid=%s", tostring(tile:hasFlag(TILESTATE_BLOCKSOLID)))
	lines[#lines + 1] = string.format("tile_teleport=%s", tostring(tile:hasFlag(TILESTATE_TELEPORT)))
	local nCreat, names = monstersNear(pos.x, pos.y, pos.z, actor:getName())
	lines[#lines + 1] = string.format("creatures_r%d=%d%s", MONSTER_RADIUS, nCreat,
		(#names > 0 and (" [" .. table.concat(names, ", ") .. "]") or ""))
	local ok = (pos.x == expected.x and pos.y == expected.y and pos.z == expected.z)
		and ground ~= nil and not tile:hasFlag(TILESTATE_BLOCKSOLID)
	return lines, (ok and "ok" or "unsafe")
end

local function runTeleportTest(actor, sampleCount)
	local flat, err = loadApplied()
	if not flat then
		actor:sendTextMessage(MESSAGE_EVENT_ADVANCE, "[bosscheck2] " .. tostring(err))
		return
	end
	local sample = flat
	if sampleCount and sampleCount > 0 then
		sample = {}
		local step = math.max(1, math.floor(#flat / sampleCount))
		for i = 1, #flat, step do
			if #sample < sampleCount then sample[#sample + 1] = flat[i] end
		end
		if #sample < sampleCount then sample[#sample + 1] = flat[#flat] end
	end
	local lines = {}
	lines[#lines + 1] = string.format("# bosscheck2 test %s | amostras=%d | actor=%s",
		os.date("%Y-%m-%d %H:%M:%S"), #sample, actor:getName())
	local index = 0
	local function step()
		index = index + 1
		local boss = sample[index]
		if not boss then
			writeFile(TEST_FILE, table.concat(lines, "\n") .. "\n")
			actor:sendTextMessage(MESSAGE_EVENT_ADVANCE, string.format("[bosscheck2] fim (%d amostras). Veja %s", #sample, TEST_FILE))
			print("[bosscheck2] test fim: " .. tostring(lines[#lines]))
			return
		end
		actor:teleportTo(Position(boss.x, boss.y, boss.z))
		local expected = { x = boss.x, y = boss.y, z = boss.z }
		addEvent(function()
			local detail, verdict = checkLanding(actor, expected)
			local line = string.format("%d\t%s\t%s\t%s", index, boss.label, table.concat(detail, " "), verdict)
			lines[#lines + 1] = line
			print("[bosscheck2] " .. line)
			step()
		end, 1200)
	end
	step()
end

-- ---------------------------------------------------------------- runner
local function findOnlinePlayer(name)
	if Game.getPlayers then
		for _, player in ipairs(Game.getPlayers()) do
			if player:getName() == name then return player end
		end
	end
	return nil
end

local function runFileCommand(line)
	local parts = {}
	for token in line:gmatch("%S+") do parts[#parts + 1] = token end
	local cmd = parts[1]
	if cmd == nil then return nil end
	if cmd == "check" then
		local total, bad, missing = runValidation(findOnlinePlayer("Hunt Tester"))
		if not total then return "check: " .. tostring(bad) end
		return string.format("check ok: entradas=%d problemas=%d sem_monster=%d", total, bad, missing)
	end
	if cmd == "names" then
		local ok, missing = runNames(findOnlinePlayer("Hunt Tester"))
		if not ok then return "names: " .. tostring(missing) end
		return string.format("names ok: existem=%d faltando=%d", ok, missing)
	end
	if cmd == "probe" then
		local x, y, z = (parts[2] or ""):match("^(%d+),(%d+),(%d+)$")
		if not x then return "probe: coordenada invalida (use X,Y,Z)" end
		x, y, z = tonumber(x), tonumber(y), tonumber(z)
		local tile = Tile(x, y, z)
		if not tile then return string.format("probe %d,%d,%d: tile=NO_TILE", x, y, z) end
		local ground = tile:getGround()
		local nCreat, names = monstersNear(x, y, z, nil)
		return string.format("probe %d,%d,%d: ground=%s name=%s solid=%s teleport=%s creatures_tile=%s monsters_r5=%d [%s]",
			x, y, z, ground and tostring(ground:getId()) or "none",
			ground and tostring(ground:getName()) or "-",
			tostring(tile:hasFlag(TILESTATE_BLOCKSOLID)),
			tostring(tile:hasFlag(TILESTATE_TELEPORT)),
			tostring(tile:getCreatureCount()), nCreat, table.concat(names, ", "))
	end
	if cmd == "test" then
		local player = findOnlinePlayer("Hunt Tester")
		if not player then return "test: personagem 'Hunt Tester' nao esta online" end
		local n = tonumber(parts[2]) or 0
		runTeleportTest(player, n)
		return "test: iniciado (resultado em " .. TEST_FILE .. ")"
	end
	return "comando desconhecido: " .. tostring(cmd)
end

local cmdTick = GlobalEvent("BossCheck2Tick")
function cmdTick.onTime(interval)
	local content = readFile(CMD_FILE)
	if not content then return true end
	local lines = {}
	for line in content:gmatch("[^\n]+") do
		line = line:gsub("\r$", "")
		if line:match("%S") then lines[#lines + 1] = line end
	end
	if #lines == 0 then return true end
	local out = {}
	for _, line in ipairs(lines) do
		local ok, result = pcall(runFileCommand, line)
		out[#out + 1] = ok and tostring(result) or ("ERRO: " .. tostring(result))
		print("[bosscheck2] cmd: " .. line .. " -> " .. out[#out])
	end
	writeFile(CMD_OUT, os.date("%Y-%m-%d %H:%M:%S") .. "\n" .. table.concat(out, "\n") .. "\n")
	writeFile(CMD_FILE, "")
	return true
end
cmdTick:interval(1000)
cmdTick:register()

-- ---------------------------------------------------------------- talkaction
local bossCheck = TalkAction("!bosscheck", "/bosscheck")
function bossCheck.onSay(player, words, param)
	local args = (param or ""):gsub("^%s+", ""):gsub("%s+$", "")
	if args == "probe" or args:match("^probe%s") then
		player:sendTextMessage(MESSAGE_EVENT_ADVANCE, "[bosscheck2] " .. runFileCommand(args))
		return true
	end
	if args == "names" then
		local ok, missing = runNames(player)
		player:sendTextMessage(MESSAGE_EVENT_ADVANCE, string.format("[bosscheck2] names: existem=%s faltando=%s (%snames.txt)", tostring(ok), tostring(missing), CHECK_DIR))
		return true
	end
	-- NOVO (11/12/2026): !bosscheck tp <parte do nome> — teleporta o CHAR QUE
	-- FALOU para o boss (validacao boss a boss; o !boss abre modal e exigiria
	-- clique).  Usa a lista APLICADA no teleporter.
	if args == "tp" or args:match("^tp%s") then
		local want = args:match("^tp%s+(.+)$") or ""
		if want == "" then
			player:sendTextMessage(MESSAGE_EVENT_ADVANCE, "[bosscheck2] use: !bosscheck tp <parte do nome>")
			return true
		end
		local flat, err = loadApplied()
		if not flat then
			player:sendTextMessage(MESSAGE_EVENT_ADVANCE, "[bosscheck2] ERRO: " .. tostring(err))
			return true
		end
		local w = want:lower()
		for _, b in ipairs(flat) do
			if b.name:lower():find(w, 1, true) then
				local pos = Position(b.x, b.y, b.z)
				player:teleportTo(pos)
				pos:sendMagicEffect(CONST_ME_TELEPORT)
				player:sendTextMessage(MESSAGE_EVENT_ADVANCE, string.format("[bosscheck2] tp: %s | %s | (%d,%d,%d)", b.name, b.quest, b.x, b.y, b.z))
				return true
			end
		end
		player:sendTextMessage(MESSAGE_EVENT_ADVANCE, "[bosscheck2] tp: nao achei boss com '" .. want .. "'")
		return true
	end
	if args == "test" or args:match("^test%s") then
		local n = tonumber(args:match("^test%s+(%d+)")) or 0
		runTeleportTest(player, n)
		return true
	end
	local total, bad, missing = runValidation(player)
	if total then
		player:sendTextMessage(MESSAGE_EVENT_ADVANCE, string.format("[bosscheck2] %d entradas, %d problemas, %d sem monster. Relatorio: %s", total, bad, missing, REPORT_FILE))
	else
		player:sendTextMessage(MESSAGE_EVENT_ADVANCE, "[bosscheck2] ERRO: " .. tostring(bad))
	end
	return true
end
bossCheck:separator(" ")
bossCheck:groupType("god")
bossCheck:register()
