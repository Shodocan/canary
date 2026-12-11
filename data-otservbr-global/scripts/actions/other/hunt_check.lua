--[[
	hunt_check.lua - validacao RUNTIME dos teleportes de HUNT (pouso, tile, MONSTROS)
	----------------------------------------------------------------------------
	Instalado em: /canary/data-otservbr-global/scripts/actions/other/hunt_check.lua
	(copia versionada em docs/reference/hunts/hunt_check.lua do repo zerobot-linux)

	O que este harness responde, hunt a hunt:
	  1. o teleporte POUSA na coordenada pedida? (pos lida != pedida => o tile
	     tem floorchange/teleporte e o jogador cai em outro lugar)
	  2. o tile de pouso e andavel? (existe, tem ground, nao e parede/agua/tile
	     de teleporte, nao tem criatura em cima)
	  3. os MONSTROS ESPERADOS daquela hunt APARECEM no scan ao vivo depois do
	     teleporte? Se nao aparecem, o harness SE APROXIMA do spawn mais proximo
	     (o servidor so materializa monstro perto de jogador e so dentro do
	     `radius` da area de spawn do world file) e reescaneia antes de concluir.

	Fontes (nenhuma coordenada/monstro embutido no script):
	  * /data/huntcheck/hunts-safe.txt        -> monstros ESPERADOS por hunt
	    (formato do parser: "LEVEL, [voc] NOME [MONSTROS] MODO localizacao LOC
	     coordenada x, y, z"; a ORDEM do arquivo e o indice usado nos relatorios)
	  * hunt_teleporter.lua (lista APLICADA, via
	    CustomSoloHuntTeleporter_getCategories()) -> coordenada que o jogador
	    realmente usa no !hunt. Divergencia contra a lista acima e reportada.
	  * /canary/data-otservbr-global/world/otservbr-monster.xml -> nomes e
	    PONTOS DE SPAWN do world file (z real = (centerz + dz) / 2).
	  * MonsterType(name) -> o nome existe como monstro no datapack?

	VAO NOMES: os colchetes do hunts-safe.txt sao rotulos da lista do usuario e
	nem sempre batem com o nome do monstro no servidor ("Exotic Spider" x "Exotic
	Cave Spider", "Corym" x "Corym Vanguard", "Swamer" x "Swarmer"). O script
	resolve por camadas (exato -> sem caixa -> tokens -> prefixo -> dist<=2) e
	anota o metodo usado; nome irresolvivel vira achado de dados.

	Comandos (talkaction god `!huntcheck`; runner por arquivo cmd.txt, sem cliente):
	  list [filtro]                 hunts (idx | level | nome | coord | monstros)
	  tp <parte do nome> [@Char]    teleporta o char para a hunt (lista aplicada)
	  probe X,Y,Z                   ground/solid/teleport/criaturas do tile + r5
	  scan [raio] [@Char]           criaturas vivas num raio + o que era esperado
	  exp <parte do nome>           o que DEVERIA ter (datapack, spawn, distancia)
	  check [de] [ate]              passada estatica (sem teleporte)
	  test [de] [ate] [@Char]       percorre teleportando e checando (pouso+tile+scan)
	  names                         nomes esperados: resolucao e problemas
	  status                        estado do harness

	Runner por arquivo (sem cliente):
	  echo "test 1 40 @Boss_Hunter_1" > /data/huntcheck/cmd.txt
	  # resposta em /data/huntcheck/cmd.out; resultado incremental em
	  # /data/huntcheck/runtime-report.txt (test) ou static-report.txt (check)

	Char do ator: token com "@" e "_" no lugar de espaco (ex.: @Hunt_Tester,
	@Boss_Hunter_1). Sem token: Hunt Tester -> Boss Hunter 1 -> primeiro online.
]]

local CHECK_DIR = rawget(_G, "HUNT_CHECK_DIR") or "/data/huntcheck/"
local SAFE_LIST = CHECK_DIR .. "hunts-safe.txt"
local CMD_FILE = CHECK_DIR .. "cmd.txt"
local CMD_OUT = CHECK_DIR .. "cmd.out"
local RUNTIME_REPORT = CHECK_DIR .. "runtime-report.txt"
local STATIC_REPORT = CHECK_DIR .. "static-report.txt"
local NAMES_REPORT = CHECK_DIR .. "names-report.txt"

local MONSTER_XML = rawget(_G, "HUNT_CHECK_MONSTER_XML")
	or "/canary/data-otservbr-global/world/otservbr-monster.xml"

-- parametros do teste ao vivo
local SETTLE_MS = 1500        -- espera apos o teleporte antes de ler/escancear
local RESCAN_MS = 2500        -- 2a leitura quando nada apareceu ainda (medido: o servidor
                              -- materializa em ~5 s um spawn ja ativado)
local APPROACH_STEPS = 3      -- tentativas de aproximacao ao spawn
local APPROACH_TILES = 4      -- tiles por passo de aproximacao
local APPROACH_MAX_DIST = 45  -- so aproxima de spawn a ate N tiles
local VPROBE_MAX_DIST = 25    -- sonda vertical: so vale a pena se o spawn em z+-1 esta perto
local APPROACH_SETTLE = 1500  -- espera apos cada passo de aproximacao
local SCAN_R = 15             -- raio padrao do scan

local WATER_GROUND_IDS = {
	[1] = true, [2] = true, [459] = true, [460] = true, [461] = true, [462] = true,
	[622] = true, [4608] = true, [4609] = true, [4610] = true, [4611] = true,
	[4612] = true, [4613] = true, [4614] = true, [8670] = true, [8671] = true,
	[727] = true, [728] = true, [729] = true, [730] = true, [2144] = true,
}

local HUNT_PATTERN = "^(%d+), %[([^%]]*)%] (.-) %[([^%]]*)%] ([%a/]+) localizacao (.-) coordenada (%d+), (%d+), (%d+)%s*$"

----------------------------------------------------------------------------
-- utilidades
----------------------------------------------------------------------------

-- ATENCAO ao fator: y do Tibia passa de 32000, entao o campo do y precisa de
-- 1e8 (y*1000 < 1e8) para nao invadir o campo do x. Com 1e6 o x era cortado
-- (32925,32134 -> 32957) e todo o calculo de distancia saia errado.
local function packed(x, y, z) return x * 100000000 + y * 1000 + z end
local function lower(s) return string.lower(tostring(s)) end
local function split(s, sep)
	local out = {}
	for part in tostring(s):gmatch("[^" .. sep .. "]+") do out[#out + 1] = part end
	return out
end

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
		print("[huntcheck] ERRO: nao consegui escrever " .. path)
		return false
	end
	fh:write(content)
	fh:close()
	return true
end

local function log(line)
	print("[huntcheck] " .. line)
end

local function isMonster(creature)
	local ok, res = pcall(function() return creature:isMonster() end)
	return ok and res == true
end

local function isWaterGround(ground)
	if not ground then return false end
	if WATER_GROUND_IDS[ground:getId()] then return true end
	local ok, name = pcall(function() return ground:getName() end)
	if ok and name then
		local l = lower(name)
		if l:find("water", 1, true) or l:find("sea", 1, true)
			or l:find("lava", 1, true) or l:find("swamp", 1, true) then
			return true
		end
	end
	return false
end

-- distancia de edicao simples (para sugerir o nome real de um rotulo errado)
local function levenshtein(a, b)
	a, b = lower(a), lower(b)
	local la, lb = #a, #b
	if la == 0 then return lb end
	if lb == 0 then return la end
	local prev, cur = {}, {}
	for j = 0, lb do prev[j] = j end
	for i = 1, la do
		cur[0] = i
		local ca = a:byte(i)
		for j = 1, lb do
			local cost = (ca == b:byte(j)) and 0 or 1
			local v = prev[j - 1] + cost
			if prev[j] + 1 < v then v = prev[j] + 1 end
			if cur[j - 1] + 1 < v then v = cur[j - 1] + 1 end
			cur[j] = v
		end
		prev, cur = cur, prev
	end
	return prev[lb]
end

----------------------------------------------------------------------------
-- lista de hunts: /data/huntcheck/hunts-safe.txt (esperados) + lista aplicada
----------------------------------------------------------------------------

local hunts -- array na ORDEM do hunts-safe.txt
local huntByKey -- "nome|localizacao" -> hunt
local applied -- "nome|localizacao" -> {x,y,z}

local function parseHuntsSafe()
	local content = readFile(SAFE_LIST)
	if not content then return nil, "sem " .. SAFE_LIST end
	local list, byKey, bad = {}, {}, {}
	local idx = 0
	for line in content:gmatch("[^\r\n]+") do
		if line:match("%S") then
			idx = idx + 1
			local level, voc, name, monsters, mode, loc, x, y, z = line:match(HUNT_PATTERN)
			if not level then
				bad[#bad + 1] = string.format("linha %d nao parseada: %s", idx, line)
			else
				local entry = {
					idx = idx, level = tonumber(level), voc = voc, name = name, loc = loc,
					mode = mode, monsters = split(monsters, ","), x = tonumber(x),
					y = tonumber(y), z = tonumber(z), raw = line,
				}
				for i, m in ipairs(entry.monsters) do entry.monsters[i] = m:gsub("^%s+", ""):gsub("%s+$", "") end
				list[#list + 1] = entry
				byKey[name .. "|" .. loc] = byKey[name .. "|" .. loc] or entry
			end
		end
	end
	return list, nil, byKey, bad
end

local function loadHunts()
	if hunts then return hunts end
	local list, err, byKey, bad = parseHuntsSafe()
	if not list then error(err) end
	hunts, huntByKey = list, byKey
	if bad and #bad > 0 then for _, b in ipairs(bad) do log("AVISO: " .. b) end end
	return hunts
end

--[[
	Le a lista APLICADA no hunt_teleporter.lua. A chave e o proprio rotulo, que e
	unico e imune ao problema de parenteses aninhados no nome/localizacao
	(ex.: "Quara Hell (Calassa / Yalahar Sunken) (Yalahar (Sunken Quarter))").
	Guarda tambem a variante sem o " [modo]" no fim, porque a lista de referencia
	e a aplicada podem divergir no modo (Solo/PT).
]]
local function loadApplied()
	if applied then return applied end
	applied = { full = {}, nomode = {} }
	local fn = rawget(_G, "CustomSoloHuntTeleporter_getCategories")
	if type(fn) ~= "function" then
		log("AVISO: hunt_teleporter.lua nao expoe CustomSoloHuntTeleporter_getCategories()")
		return applied
	end
	local ok, cats = pcall(fn)
	if not ok or type(cats) ~= "table" then
		log("AVISO: falha ao ler a lista aplicada: " .. tostring(cats))
		return applied
	end
	for _, cat in ipairs(cats) do
		for _, h in ipairs(cat.hunts or {}) do
			local label, x, y, z = h[1], h[2], h[3], h[4]
			local _, rest = label:match("^(%d+) %| (.*)$")
			rest = rest or label
			local rec = { x = x, y = y, z = z, label = label, range = cat.name }
			applied.full[rest] = rec
			applied.nomode[(rest:gsub("%s*%[[^%]]*%]%s*$", ""))] = rec
		end
	end
	return applied
end

-- devolve a entrada aplicada da hunt (ou nil)
local function appliedFor(h)
	local ap = loadApplied()
	local base = h.name .. " (" .. h.loc .. ")"
	return ap.full[base .. " [" .. (h.mode or "Solo") .. "]"] or ap.nomode[base]
end

-- devolve a hunt com a coordenada APLICADA (e flag de divergencia)
local function huntCoord(hunt)
	local ap = appliedFor(hunt)
	if ap then
		return ap.x, ap.y, ap.z, true
	end
	return hunt.x, hunt.y, hunt.z, false
end

local function selectRange(from, to)
	local list = loadHunts()
	from = tonumber(from) or 1
	to = tonumber(to) or #list
	local out = {}
	for _, h in ipairs(list) do
		if h.idx >= from and h.idx <= to then out[#out + 1] = h end
	end
	return out
end

local function findHunt(query)
	local list = loadHunts()
	local q = lower(query)
	local hits = {}
	for _, h in ipairs(list) do
		if lower(h.name):find(q, 1, true) then hits[#hits + 1] = h end
	end
	return hits
end

----------------------------------------------------------------------------
-- world file: nomes com spawn e pontos de spawn
----------------------------------------------------------------------------

local spawnNames   -- nome -> true (tem ao menos 1 ponto no world)
local spawnPoints  -- nome -> array de packed(x,y,z)
local spawnAnyZ    -- z -> array de packed(x,y,z) (densidade da regiao)
local spawnLower   -- nome em minusculas -> nome real (para resolver rotulos)
local resolved     -- rotulo esperado -> {names={...}, method=...}

local function loadSpawns()
	if spawnNames then return spawnNames end
	spawnNames, spawnPoints, spawnAnyZ, spawnLower = {}, {}, {}, {}
	local text = readFile(MONSTER_XML)
	if not text then
		log("AVISO: sem " .. MONSTER_XML .. " (spawn do mundo indisponivel)")
		return spawnNames
	end
	local nArea, nPt = 0, 0
	for cx, cy, cz, body in text:gmatch('<monster centerx="(%d+)" centery="(%d+)" centerz="(%d+)"[^>]*>(.-)</monster>') do
		nArea = nArea + 1
		cx, cy, cz = tonumber(cx), tonumber(cy), tonumber(cz)
		for name, dx, dy, dz in body:gmatch('<monster name="([^"]+)" x="(-?%d+)" y="(-?%d+)" z="(-?%d+)"') do
			local x = cx + tonumber(dx)
			local y = cy + tonumber(dy)
			local z = math.floor((cz + tonumber(dz)) / 2)
			spawnNames[name] = true
			spawnLower[lower(name)] = name
			local p = spawnPoints[name]
			if not p then p = {} spawnPoints[name] = p end
			p[#p + 1] = packed(x, y, z)
			local az = spawnAnyZ[z]
			if not az then az = {} spawnAnyZ[z] = az end
			az[#az + 1] = packed(x, y, z)
			nPt = nPt + 1
		end
	end
	log(string.format("world file: %d areas, %d pontos de spawn, %d nomes distintos", nArea, nPt, (function()
		local n = 0 for _ in pairs(spawnNames) do n = n + 1 end return n
	end)()))
	return spawnNames
end

local function spawnExists(name) loadSpawns() return spawnNames[name] == true end

-- distancia minima de um nome esperado ate (x,y,z), tolerando dz (0 = mesmo andar)
local function nearestSpawn(name, x, y, z, dzTol, maxd)
	loadSpawns()
	local p = spawnPoints[name]
	if not p then return nil end
	local best
	for _, pk in ipairs(p) do
		local px = math.floor(pk / 100000000)
		local py = math.floor((pk % 100000000) / 1000)
		local pz = pk % 1000
		if math.abs(pz - z) <= dzTol then
			local d = math.max(math.abs(px - x), math.abs(py - y))
			if (not maxd or d <= maxd) and (not best or d < best.d) then
				best = { d = d, x = px, y = py, z = pz, name = name }
			end
		end
	end
	return best
end

-- contagem de spawns de QUALQUER monstro num raio (densidade da regiao)
local function spawnDensity(x, y, z, r)
	loadSpawns()
	local az = spawnAnyZ[z]
	if not az then return 0 end
	local n = 0
	for _, pk in ipairs(az) do
		local px = math.floor(pk / 100000000)
		local py = math.floor((pk % 100000000) / 1000)
		if math.abs(px - x) <= r and math.abs(py - y) <= r then n = n + 1 end
	end
	return n
end

--[[
	Resolve um rotulo esperado para nome(s) REAIS de monstro do servidor.
	Camadas: exato -> sem caixa -> tokens contidos -> prefixo -> edicao <= 2.
	Usa MonsterType() (datapack) e o indice do world file como candidatos.
]]
local function resolveLabel(label)
	if resolved then
		if resolved[label] then return resolved[label] end
	else
		resolved = {}
	end
	local function try(cand)
		if not cand or cand == "" then return false end
		local ok, mt = pcall(MonsterType, cand)
		return ok and mt ~= nil
	end
	local direct = label
	if try(direct) then
		resolved[label] = { names = { direct }, method = "exato" }
		return resolved[label]
	end
	local cands = {}
	local lc = lower(label)
	local ltokens = {}
	for tok in lc:gmatch("%a+") do ltokens[#ltokens + 1] = tok end
	local bestEdit, bestEditName = nil, nil
	loadSpawns()
	for ln, name in pairs(spawnLower) do
		if ln == lc then
			resolved[label] = { names = { name }, method = "sem_caixa" }
			return resolved[label]
		end
		local all = #ltokens > 0
		for _, tok in ipairs(ltokens) do
			if not ln:find(tok, 1, true) then all = false break end
		end
		if all then
			local slot = resolved["\1" .. label]
			if not slot then slot = { names = {}, method = "tokens" } resolved["\1" .. label] = slot end
			slot.names[#slot.names + 1] = name
		end
		if ln:sub(1, #lc) == lc or lc:sub(1, #ln) == ln then
			local slot = resolved["\2" .. label]
			if not slot then slot = { names = {}, method = "prefixo" } resolved["\2" .. label] = slot end
			slot.names[#slot.names + 1] = name
		end
		local d = levenshtein(label, name)
		if d <= 2 and (not bestEdit or d < bestEdit) then bestEdit, bestEditName = d, name end
	end
	if resolved["\1" .. label] then
		resolved[label] = resolved["\1" .. label]
		return resolved[label]
	end
	if resolved["\2" .. label] then
		resolved[label] = resolved["\2" .. label]
		return resolved[label]
	end
	if bestEditName then
		resolved[label] = { names = { bestEditName }, method = "edicao" }
		return resolved[label]
	end
	resolved[label] = { names = {}, method = "nao_resolvido" }
	return resolved[label]
end

-- nome de criatura viva conta como "esperado"?
local function expectedMatcher(monsters)
	local want, variants = {}, {}
	for _, m in ipairs(monsters) do
		want[lower(m)] = true
		local r = resolveLabel(m)
		for _, n in ipairs(r.names) do variants[lower(n)] = true end
	end
	return function(creatureName)
		local ln = lower(creatureName)
		if want[ln] or variants[ln] then return true end
		return false
	end
end

----------------------------------------------------------------------------
-- tile e criaturas
----------------------------------------------------------------------------

local function tileStatus(x, y, z)
	local tile = Tile(x, y, z)
	if not tile then return "no_tile", nil, nil end
	local ground = tile:getGround()
	if not ground then return "no_ground", tile, nil end
	if tile:hasFlag(TILESTATE_BLOCKSOLID) then return "wall", tile, ground end
	if tile:hasFlag(TILESTATE_TELEPORT) then return "teleport", tile, ground end
	if isWaterGround(ground) then return "water", tile, ground end
	local creatures = tile:getCreatures()
	if creatures then
		for _, c in ipairs(creatures) do
			if isMonster(c) then return "creature", tile, ground end
		end
	end
	return "ok", tile, ground
end

local function scanAround(x, y, z, r)
	local spec = Game.getSpectators(Position(x, y, z), false, false, r, r, r, r)
	local out = {}
	if spec then
		for _, c in ipairs(spec) do
			if isMonster(c) then
				local p = c:getPosition()
				out[#out + 1] = {
					name = c:getName(), x = p.x, y = p.y, z = p.z,
					d = math.max(math.abs(p.x - x), math.abs(p.y - y)),
				}
			end
		end
	end
	table.sort(out, function(a, b) return a.d < b.d end)
	return out
end

----------------------------------------------------------------------------
-- ator
----------------------------------------------------------------------------

local function findOnlinePlayer(name)
	if not Game.getPlayers then return nil end
	for _, p in ipairs(Game.getPlayers()) do
		if name and lower(p:getName()) == lower(name) then return p end
	end
	return nil
end

local function defaultActor()
	for _, cand in ipairs({ "Hunt Tester", "Boss Hunter 1" }) do
		local p = findOnlinePlayer(cand)
		if p then return p end
	end
	if Game.getPlayers then
		for _, p in ipairs(Game.getPlayers()) do return p end
	end
	return nil
end

-- token "@Nome_Com_Underline" -> char; devolve actor, err
local function actorFromToken(token)
	if not token then
		local p = defaultActor()
		if not p then return nil, "nenhum personagem online" end
		return p
	end
	local name = token:gsub("^@", ""):gsub("_", " ")
	local p = findOnlinePlayer(name)
	if not p then return nil, "personagem '" .. name .. "' nao esta online" end
	return p
end

local function tokenName(t)
	return t and t:match("^@(.+)$")
end

----------------------------------------------------------------------------
-- comandos
----------------------------------------------------------------------------

local function fmtCoord(x, y, z) return string.format("%d,%d,%d", x, y, z) end

local function cmdList(filter)
	local list = loadHunts()
	local lines = {}
	local q = filter and lower(filter)
	for _, h in ipairs(list) do
		if not q or lower(h.name):find(q, 1, true) or lower(h.loc):find(q, 1, true) then
			local x, y, z, isApplied = huntCoord(h)
			lines[#lines + 1] = string.format("%d\t%d\t%s\t%s\t%s\t%s\tdiverg=%s",
				h.idx, h.level, h.name, h.loc, fmtCoord(x, y, z),
				table.concat(h.monsters, ", "), isApplied and (x ~= h.x or y ~= h.y or z ~= h.z) and "SIM" or "nao")
		end
	end
	return string.format("list: %d hunt(s)%s\n%s", #lines,
		filter and (" filtro='" .. filter .. "'") or "", table.concat(lines, "\n"))
end

local function cmdTp(query, token)
	local hits = findHunt(query)
	if #hits == 0 then return "tp: nenhuma hunt com '" .. query .. "'" end
	local h = hits[1]
	local x, y, z = huntCoord(h)
	local actor, err = actorFromToken(token)
	if not actor then return "tp: " .. err end
	actor:teleportTo(Position(x, y, z))
	Position(x, y, z):sendMagicEffect(CONST_ME_TELEPORT)
	return string.format("tp: %s | %s | %s -> %s", h.name, h.loc, actor:getName(), fmtCoord(x, y, z))
end

local function cmdProbe(x, y, z)
	x, y, z = tonumber(x), tonumber(y), tonumber(z)
	if not x or not y or not z then return "probe: use X,Y,Z" end
	local status, tile, ground = tileStatus(x, y, z)
	local lines = { string.format("probe %s: status=%s ground=%s ground_name=%s solid=%s teleport=%s",
		fmtCoord(x, y, z), status, ground and tostring(ground:getId()) or "-",
		ground and tostring(ground:getName()) or "-",
		tile and tostring(tile:hasFlag(TILESTATE_BLOCKSOLID)) or "-",
		tile and tostring(tile:hasFlag(TILESTATE_TELEPORT)) or "-") }
	local spec = scanAround(x, y, z, 5)
	local names = {}
	for _, c in ipairs(spec) do names[#names + 1] = c.name .. "@" .. c.d end
	lines[#lines + 1] = string.format("criaturas_r5=%d [%s]", #spec, table.concat(names, ", "))
	return table.concat(lines, "\n")
end

local function cmdScan(r, token)
	local actor, err = actorFromToken(token)
	if not actor then return "scan: " .. err end
	r = tonumber(r) or SCAN_R
	local pos = actor:getPosition()
	local live = scanAround(pos.x, pos.y, pos.z, r)
	-- hunt mais proxima (mesmo z tem prioridade)
	local best, bestList
	for _, h in ipairs(loadHunts()) do
		local hx, hy, hz = huntCoord(h)
		if hz == pos.z then
			local d = math.max(math.abs(hx - pos.x), math.abs(hy - pos.y))
			if not best or d < best then best, bestList = d, h end
		end
	end
	local lines = { string.format("scan %s raio=%d char=%s pos=%s: %d criatura(s)",
		fmtCoord(pos.x, pos.y, pos.z), r, actor:getName(), fmtCoord(pos.x, pos.y, pos.z), #live) }
	for _, c in ipairs(live) do
		lines[#lines + 1] = string.format("  d=%-3d %s%s", c.d, c.name,
			c.d == 0 and " (NO TILE)" or "")
	end
	if bestList then
		local _, _, _, ap = huntCoord(bestList)
		local matcher = expectedMatcher(bestList.monsters)
		local found = {}
		for _, c in ipairs(live) do
			if matcher(c.name) then found[#found + 1] = c.name .. "@" .. c.d end
		end
		lines[#lines + 1] = string.format("hunt mais proxima: #%d %s (%d tiles) esperados=[%s] achados=%d%s",
			bestList.idx, bestList.name, best, table.concat(bestList.monsters, ", "), #found,
			(#found > 0 and (" -> " .. table.concat(found, ", ")) or ""))
		if ap then lines[#lines + 1] = "(coordenada aplicada no teleporter)" end
	end
	return table.concat(lines, "\n")
end

local function cmdExp(query)
	local hits = findHunt(query)
	if #hits == 0 then return "exp: nenhuma hunt com '" .. query .. "'" end
	local h = hits[1]
	local x, y, z, ap = huntCoord(h)
	local lines = { string.format("exp #%d %s (%s) coord=%s%s", h.idx, h.name, h.loc, fmtCoord(x, y, z),
		ap and "" or " [SEM ENTRADA APLICADA]") }
	if ap and (x ~= h.x or y ~= h.y or z ~= h.z) then
		lines[#lines + 1] = string.format("  DIVERGENCIA: hunts-safe diz %s", fmtCoord(h.x, h.y, h.z))
	end
	lines[#lines + 1] = string.format("  tile=%s | spawns de qualquer monstro: r15=%d r30=%d r60=%d",
		(tileStatus(x, y, z)), spawnDensity(x, y, z, 15), spawnDensity(x, y, z, 30), spawnDensity(x, y, z, 60))
	for _, m in ipairs(h.monsters) do
		local ok, mt = pcall(MonsterType, m)
		local tipo = (ok and mt ~= nil) and "ok" or "INEXISTENTE"
		local r = resolveLabel(m)
		local world = spawnExists(m) and "tem_spawn" or "ZERO_SPAWN"
		local ns = nearestSpawn(m, x, y, z, 0, nil)
		local nz = nearestSpawn(m, x, y, z, 1, nil)
		local resolv = (#r.names > 0) and (" -> " .. table.concat(r.names, ", ") .. " [" .. r.method .. "]") or ""
		lines[#lines + 1] = string.format("  esperado '%s': tipo=%s %s | mesmo_z=%s | z+-1=%s%s",
			m, tipo, world,
			ns and (ns.d .. " (" .. fmtCoord(ns.x, ns.y, ns.z) .. ")") or "nenhum",
			nz and (nz.d .. " (" .. fmtCoord(nz.x, nz.y, nz.z) .. ")") or "nenhum", resolv)
		if tipo == "INEXISTENTE" or world == "ZERO_SPAWN" then
			local suggestion
			for _, n in ipairs(r.names) do suggestion = n break end
			if suggestion then
				lines[#lines + 1] = string.format("    SUGESTAO: usar '%s' no lugar de '%s'", suggestion, m)
			end
		end
	end
	return table.concat(lines, "\n")
end

--[[
	Checagem DIRETA de nome de monstro (prova de resolucao de rotulo):
	MonsterType(nome) e o lookup case-insensitive do servidor; o nome real no
	world file vem do proprio indice de spawn. Serve para provar que um rotulo
	corrigido resolve e para medir "existe mas sem spawn".
]]
local function cmdMtype(query)
	if not query or query == "" then return "mtype: use 'mtype <nome do monstro>'" end
	local ok, mt = pcall(MonsterType, query)
	local exists = ok and mt ~= nil
	loadSpawns()
	local canonical = spawnLower[lower(query)]
	local n = canonical and #(spawnPoints[canonical] or {}) or 0
	return string.format("mtype '%s': MonsterType=%s | nome_no_world=%s | spawns=%d",
		query, exists and "EXISTE" or "INEXISTENTE", canonical or "-", n)
end

-- veredito da hunt a partir dos sinais coletados
local function verdictFor(h, live, expectedFound, landedOk, tileOk, via)
	if not landedOk then return "pouso_errado" end
	if not tileOk then return "tile_ruim" end
	if #expectedFound > 0 then return "ok" end
	-- nada esperado vivo: decide pelo world file (o que o servidor pode materializar)
	local anySameZ, anyWorld = false, false
	for _, m in ipairs(h.monsters) do
		local names = { m }
		local r = resolveLabel(m)
		for _, n in ipairs(r.names) do names[#names + 1] = n end
		for _, n in ipairs(names) do
			if spawnExists(n) then anyWorld = true end
			if nearestSpawn(n, h.x, h.y, h.z, 0, nil) then anySameZ = true end
		end
	end
	if anySameZ then return "pouso_ok_sem_monstro" end
	if anyWorld then return "pouso_ok_sem_monstro" end
	return "sem_monstro_no_mapa"
end

local function staticReport(from, to)
	local list = selectRange(from, to)
	local lines = { string.format("# huntcheck static %s | hunts=%d..%d total=%d",
		os.date("%Y-%m-%d %H:%M:%S"), list[1] and list[1].idx or 0, list[#list] and list[#list].idx or 0, #list) }
	lines[#lines + 1] = table.concat({ "idx", "level", "nome", "coord", "tile", "solid", "teleport", "r15_qualquer",
		"esperados_sem_tipo", "esperados_sem_spawn", "min_esperado_mesmo_z", "min_esperado_z+-1" }, "\t")
	local counts = {}
	for _, h in ipairs(list) do
		local x, y, z = huntCoord(h)
		local status, tile, ground = tileStatus(x, y, z)
		local semTipo, semSpawn = {}, {}
		local minSame, minZ = nil, nil
		for _, m in ipairs(h.monsters) do
			local ok, mt = pcall(MonsterType, m)
			if not ok or mt == nil then semTipo[#semTipo + 1] = m end
			if not spawnExists(m) then semSpawn[#semSpawn + 1] = m end
			local ns = nearestSpawn(m, x, y, z, 0, nil)
			if ns and (not minSame or ns.d < minSame) then minSame = ns.d end
			local nz = nearestSpawn(m, x, y, z, 1, nil)
			if nz and (not minZ or nz.d < minZ) then minZ = nz.d end
			local r = resolveLabel(m)
			for _, n in ipairs(r.names) do
				local ns2 = nearestSpawn(n, x, y, z, 0, nil)
				if ns2 and (not minSame or ns2.d < minSame) then minSame = ns2.d end
				local nz2 = nearestSpawn(n, x, y, z, 1, nil)
				if nz2 and (not minZ or nz2.d < minZ) then minZ = nz2.d end
			end
		end
		local v = "ok"
		if status ~= "ok" then v = "tile_" .. status end
		counts[v] = (counts[v] or 0) + 1
		lines[#lines + 1] = table.concat({
			h.idx, h.level, h.name, fmtCoord(x, y, z), status,
			tile and tostring(tile:hasFlag(TILESTATE_BLOCKSOLID)) or "-",
			tile and tostring(tile:hasFlag(TILESTATE_TELEPORT)) or "-",
			spawnDensity(x, y, z, 15),
			table.concat(semTipo, ","), table.concat(semSpawn, ","),
			minSame or "-", minZ or "-",
		}, "\t")
	end
	lines[#lines + 1] = "# resultado: " .. (function()
		local parts = {}
		for k, v in pairs(counts) do parts[#parts + 1] = k .. "=" .. v end
		table.sort(parts)
		return table.concat(parts, " ")
	end)()
	writeFile(STATIC_REPORT, table.concat(lines, "\n") .. "\n")
	return #list, STATIC_REPORT
end

local function namesReport(from, to)
	local list = selectRange(from, to)
	local lines = { string.format("# huntcheck names %s", os.date("%Y-%m-%d %H:%M:%S")) }
	local semTipo, semSpawn, semResol = {}, {}, {}
	for _, h in ipairs(list) do
		for _, m in ipairs(h.monsters) do
			local ok, mt = pcall(MonsterType, m)
			if not ok or mt == nil then semTipo[#semTipo + 1] = string.format("#%d %s -> '%s'", h.idx, h.name, m) end
			if not spawnExists(m) then semSpawn[#semSpawn + 1] = string.format("#%d %s -> '%s'", h.idx, h.name, m) end
			local r = resolveLabel(m)
			if #r.names == 0 then semResol[#semResol + 1] = string.format("#%d %s -> '%s'", h.idx, h.name, m) end
		end
	end
	lines[#lines + 1] = string.format("rotulos=%d", (function() local n = 0 for _, h in ipairs(list) do n = n + #h.monsters end return n end)())
	lines[#lines + 1] = "SEM TIPO NO DATAPACK (" .. #semTipo .. "):"
	for _, l in ipairs(semTipo) do lines[#lines + 1] = "  " .. l end
	lines[#lines + 1] = "SEM NENHUM SPAWN NO WORLD (" .. #semSpawn .. "):"
	for _, l in ipairs(semSpawn) do lines[#lines + 1] = "  " .. l end
	writeFile(NAMES_REPORT, table.concat(lines, "\n") .. "\n")
	return #semTipo, #semSpawn, NAMES_REPORT
end

----------------------------------------------------------------------------
-- teste ao vivo: teleporta, confere pouso/tile, escaneia, tenta aproximar
----------------------------------------------------------------------------

local function runTest(actor, from, to)
	local list = selectRange(from, to)
	local lines = { string.format(
		"# huntcheck test %s | hunts=%d..%d (%d) | actor=%s | settle=%dms rescan=%dms passos=%d raio=%d",
		os.date("%Y-%m-%d %H:%M:%S"), from, to, #list, actor:getName(), SETTLE_MS, RESCAN_MS,
		APPROACH_STEPS, SCAN_R) }
	lines[#lines + 1] = table.concat({ "idx", "level", "nome", "coord_pedida", "pos_lida", "pouso",
		"tile", "parede", "teleporte", "vivos", "esperados_achados", "via", "dist_spawn_esperado",
		"vivos_nomes", "veredito" }, "\t")
	writeFile(RUNTIME_REPORT, table.concat(lines, "\n") .. "\n")

	local index = 0
	local st = {}
	local advance

	local function finish()
		local counts = {}
		for i = 3, #lines do
			local v = lines[i]:match("\t([^\t]+)$")
			if v then counts[v] = (counts[v] or 0) + 1 end
		end
		local parts = {}
		for k, v in pairs(counts) do parts[#parts + 1] = k .. "=" .. v end
		table.sort(parts)
		lines[#lines + 1] = "# resultado: " .. table.concat(parts, " ")
		writeFile(RUNTIME_REPORT, table.concat(lines, "\n") .. "\n")
		log("test fim: " .. table.concat(parts, " "))
		actor:sendTextMessage(MESSAGE_EVENT_ADVANCE, string.format("[huntcheck] fim (%d hunts). %s", #list, RUNTIME_REPORT))
	end

	local function minExpectedDist(h, px, py, pz, dzTol)
		local best
		for _, m in ipairs(h.monsters) do
			local names = { m }
			local r = resolveLabel(m)
			for _, n in ipairs(r.names) do names[#names + 1] = n end
			for _, n in ipairs(names) do
				local ns = nearestSpawn(n, px, py, pz, dzTol, nil)
				if ns and (not best or ns.d < best.d) then best = ns end
			end
		end
		return best
	end

	local function takeFound(h, live)
		local matcher = expectedMatcher(h.monsters)
		for _, c in ipairs(live) do
			if matcher(c.name) then st.found[#st.found + 1] = c.name .. "@" .. c.d end
		end
	end

	local function mergeLive(live)
		for _, c in ipairs(live) do st.live[#st.live + 1] = c end
	end

	local function liveNames()
		local out = {}
		for i = 1, math.min(8, #st.live) do out[#out + 1] = st.live[i].name .. "@" .. st.live[i].d end
		return table.concat(out, " ")
	end

	local function record(h, requested)
		local md = minExpectedDist(h, requested.x, requested.y, requested.z, 1)
		local tileOk = (st.status == "ok" or st.status == "creature")
		local v = verdictFor(h, st.live, st.found, st.landedOk, tileOk, st.via)
		local bad = (st.status == "wall" or st.status == "no_ground" or st.status == "no_tile"
			or st.status == "water")
		local line = table.concat({
			h.idx, h.level, h.name, fmtCoord(requested.x, requested.y, requested.z),
			fmtCoord(st.pos.x, st.pos.y, st.pos.z), st.landedOk and "OK" or "DIFERENTE",
			st.status, tostring(bad), tostring(st.status == "teleport"),
			#st.live, table.concat(st.found, ","), st.via, md and md.d or "-", liveNames(), v,
		}, "\t")
		lines[#lines + 1] = line
		writeFile(RUNTIME_REPORT, table.concat(lines, "\n") .. "\n")
		log(v .. " #" .. h.idx .. " " .. h.name .. " " .. fmtCoord(st.pos.x, st.pos.y, st.pos.z)
			.. " vivos=" .. #st.live .. " achados=" .. #st.found)
		advance()
	end

	local finishHunt -- declarado antes: approach() usa
	local function approach(h, requested, attempt)
		if attempt > APPROACH_STEPS then
			return finishHunt(h, requested)
		end
		local pos = actor:getPosition()
		local target = minExpectedDist(h, pos.x, pos.y, pos.z, 0)
			or minExpectedDist(h, pos.x, pos.y, pos.z, 1)
		if not target or target.d > APPROACH_MAX_DIST then
			return finishHunt(h, requested)
		end
		local dx, dy = target.x - pos.x, target.y - pos.y
		local nx, ny
		if math.abs(dx) <= APPROACH_TILES and math.abs(dy) <= APPROACH_TILES then
			nx, ny = target.x, target.y
		else
			nx = pos.x + math.max(-APPROACH_TILES, math.min(APPROACH_TILES, dx))
			ny = pos.y + math.max(-APPROACH_TILES, math.min(APPROACH_TILES, dy))
		end
		if nx == pos.x and ny == pos.y then nx = pos.x + APPROACH_TILES end
		addEvent(function()
			actor:teleportTo(Position(nx, ny, pos.z))
			addEvent(function()
				local live = scanAround(nx, ny, pos.z, SCAN_R)
				mergeLive(live)
				takeFound(h, live)
				st.via = "aprox" .. attempt
				log(string.format("aprox %d #%d %s -> %d,%d,%d (alvo %s d=%d) vivos=%d",
					attempt, h.idx, h.name, nx, ny, pos.z, target.name, target.d, #live))
				if #st.found > 0 then return record(h, requested) end
				addEvent(function()
					local live2 = scanAround(nx, ny, pos.z, SCAN_R)
					mergeLive(live2)
					takeFound(h, live2)
					if #st.found > 0 then return record(h, requested) end
					approach(h, requested, attempt + 1)
				end, RESCAN_MS)
			end, APPROACH_SETTLE)
		end, 0)
	end

	-- sonda VERTICAL: quando no mesmo andar nao ha spawn util, tenta o andar de
	-- cima/baixo (muita hunt da lista pousa na superficie e o monstro esta na
	-- caverna: buraco/escada a poucos tiles). Reporta o resultado.
	local function vprobe(h, requested, dirs)
		if #dirs == 0 then return record(h, requested) end
		local dz = table.remove(dirs, 1)
		local t = minExpectedDist(h, requested.x, requested.y, requested.z + dz, 0)
		if not t or t.d > VPROBE_MAX_DIST then return vprobe(h, requested, dirs) end
		addEvent(function()
			actor:teleportTo(Position(t.x, t.y, t.z))
			addEvent(function()
				local live = scanAround(t.x, t.y, t.z, SCAN_R)
				mergeLive(live)
				takeFound(h, live)
				if #st.found > 0 then
					st.via = "vprobe_z" .. (dz > 0 and "+" or "") .. dz
					return record(h, requested)
				end
				actor:teleportTo(Position(requested.x, requested.y, requested.z))
				addEvent(function() vprobe(h, requested, dirs) end, 800)
			end, APPROACH_SETTLE)
		end, 0)
	end

	-- uma passada vertical so, depois fecha o veredito
	finishHunt = function(h, requested)
		if not st.vp then
			st.vp = true
			return vprobe(h, requested, { -1, 1 })
		end
		return record(h, requested)
	end

	local function landing(h, requested)
		local pos = actor:getPosition()
		st.pos = pos
		st.landedOk = (pos.x == requested.x and pos.y == requested.y and pos.z == requested.z)
		st.status = (tileStatus(pos.x, pos.y, pos.z))
		st.via = "pouso"
		st.vp = nil -- sonda vertical e por hunt (st e reaproveitado)
		st.live, st.found = {}, {}
		local live = scanAround(requested.x, requested.y, requested.z, SCAN_R)
		mergeLive(live)
		takeFound(h, live)
		if #st.found > 0 then return record(h, requested) end
		addEvent(function()
			local live2 = scanAround(requested.x, requested.y, requested.z, SCAN_R)
			mergeLive(live2)
			takeFound(h, live2)
			if #st.found > 0 then return record(h, requested) end
			approach(h, requested, 1)
		end, RESCAN_MS)
	end

	advance = function()
		index = index + 1
		local h = list[index]
		if not h then return finish() end
		local x, y, z = huntCoord(h)
		local requested = { x = x, y = y, z = z }
		actor:teleportTo(Position(x, y, z))
		addEvent(function() landing(h, requested) end, SETTLE_MS)
	end

	advance()
end

----------------------------------------------------------------------------
-- scanat: declarado AQUI (antes do runner) porque o despacho por arquivo e um
-- local anterior ao corpo da funcao; um `local function` depois nao seria visto.
----------------------------------------------------------------------------
local scanatSeq = 0
local SCANAT_STEP = 11000
local SCANAT_SETTLE = 3500
local SCANAT_REPORT = CHECK_DIR .. "scanat-report.txt"
local cmdScanAt

----------------------------------------------------------------------------
-- runner por arquivo
----------------------------------------------------------------------------

local function runFileCommand(line)
	local parts = {}
	for token in line:gmatch("%S+") do parts[#parts + 1] = token end
	local cmd = parts[1]
	if cmd == nil then return nil end
	-- ultimo token "@Char" e o ator (opcional) e sai do resto da linha
	local token
	if parts[#parts] and parts[#parts]:match("^@") then token = parts[#parts] end
	local rest = line
	if token then rest = rest:gsub("%s*" .. token:gsub("([%p])", "%%%1") .. "%s*$", "") end
	local args = rest:gsub("^%s*%S+%s*", ""):gsub("%s+$", "")

	if cmd == "list" then
		return cmdList(args ~= "" and args or nil):sub(1, 20000)
	end
	if cmd == "tp" then
		if args == "" then return "tp: use 'tp <parte do nome> [@Char]'" end
		return cmdTp(args, token)
	end
	if cmd == "probe" then
		local x, y, z = args:match("^(%d+),%s*(%d+),%s*(%d+)$")
		return cmdProbe(x, y, z)
	end
	if cmd == "scan" then
		local r = args:match("^(%d+)")
		return cmdScan(r, token):sub(1, 20000)
	end
	if cmd == "exp" then return cmdExp(args) end
	if cmd == "mtype" then return cmdMtype(args) end
	if cmd == "scanat" then
		local x, y, z, r = args:match("^(%d+),%s*(%d+),%s*(%d+),?%s*(%d*)")
		return cmdScanAt(x, y, z, r, token)
	end
	if cmd == "names" then
		local a, b, c = args:match("^(%d*)%s*(%d*)$")
		local a2, b2, path = namesReport(a, b)
		return string.format("names: sem_tipo=%d sem_spawn=%d -> %s", a2, b2, path)
	end
	if cmd == "status" then
		local list = loadHunts()
		local ap = loadApplied()
		local n = 0 for _ in pairs(ap.full) do n = n + 1 end
		return string.format("status: hunts=%d aplicadas=%d world=%s xml=%s",
			#list, n, spawnNames and "carregado" or "nao_carregado", MONSTER_XML)
	end
	if cmd == "check" then
		local a, b = args:match("^(%d*)%s*(%d*)$")
		local total, path = staticReport(a, b)
		return string.format("check: %d hunts -> %s", total, path)
	end
	if cmd == "test" then
		local a, b = args:match("^(%d*)%s*(%d*)$")
		local actor, err = actorFromToken(token)
		if not actor then return "test: " .. err end
		runTest(actor, tonumber(a) or 1, tonumber(b) or 9999)
		return string.format("test: iniciado %s..%s char=%s -> %s", tostring(a or 1), tostring(b or 9999),
			actor:getName(), RUNTIME_REPORT)
	end
	return "comando desconhecido: " .. tostring(cmd)
end

local cmdTick = GlobalEvent("HuntCheckTick")
function cmdTick.onTime(interval)
	local content = readFile(CMD_FILE)
	if not content then return true end
	local cmds = {}
	for line in content:gmatch("[^\r\n]+") do
		line = line:gsub("\r$", "")
		if line:match("%S") then cmds[#cmds + 1] = line end
	end
	if #cmds == 0 then return true end
	scanatSeq = 0
	local out = {}
	for _, c in ipairs(cmds) do
		local ok, result = pcall(runFileCommand, c)
		out[#out + 1] = ok and tostring(result) or ("ERRO: " .. tostring(result))
		log("cmd: " .. c .. " -> " .. out[#out])
	end
	writeFile(CMD_OUT, os.date("%Y-%m-%d %H:%M:%S") .. "\n" .. table.concat(out, "\n") .. "\n")
	writeFile(CMD_FILE, "")
	return true
end
cmdTick:interval(1000)
cmdTick:register()

----------------------------------------------------------------------------
-- scanat: PROVA DE SPAWN (teleporta o ator no ponto e escaneia em volta)
-- Uso por arquivo: scanat X,Y,Z [raio] [@Char]  (raio default 8)
-- Cada linha do lote e agendada com passo SCANAT_STEP para nao se atropelarem;
-- resultado vai para /data/huntcheck/scanat-report.txt (truncado no 1o do lote).
----------------------------------------------------------------------------
cmdScanAt = function(x, y, z, r, token)
	x, y, z = tonumber(x), tonumber(y), tonumber(z)
	if not x or not y or not z then return "scanat: use X,Y,Z [raio] [@Char]" end
	local actor, err = actorFromToken(token)
	if not actor then return "scanat: " .. err end
	r = tonumber(r) or 8
	scanatSeq = scanatSeq + 1
	local seq = scanatSeq
	local function oneShot(tag)
		local live = scanAround(x, y, z, r)
		local parts = {}
		for _, c in ipairs(live) do parts[#parts + 1] = string.format("%s@%d", c.name, c.d) end
		local p = actor:getPosition()
		local fh = io.open(SCANAT_REPORT, (seq == 1 and tag == "t1") and "w" or "a")
		if fh then
			fh:write(string.format("%d,%d,%d\t%s\ttile=%s\tchar=%s\tpos=%d,%d,%d\tvivos=%d\t[%s]\n",
				x, y, z, tag, tileStatus(x, y, z), actor:getName(), p.x, p.y, p.z, #live, table.concat(parts, ", ")))
			fh:close()
		end
		log(string.format("scanat %s %s vivos=%d", fmtCoord(x, y, z), tag, #live))
	end
	addEvent(function()
		if actor:isRemoved() then return end
		actor:teleportTo(Position(x, y, z))
		addEvent(function() oneShot("t1") end, SCANAT_SETTLE)
		addEvent(function() oneShot("t2") end, SCANAT_SETTLE * 2 + 6000)
	end, (seq - 1) * SCANAT_STEP)
	return string.format("scanat %s r=%d agendado (#%d)", fmtCoord(x, y, z), r, seq)
end

----------------------------------------------------------------------------
-- talkaction
----------------------------------------------------------------------------

local huntCheck = TalkAction("!huntcheck", "/huntcheck")
function huntCheck.onSay(player, words, param)
	local args = (param or ""):gsub("^%s+", ""):gsub("%s+$", "")
	local first = args:match("^(%S+)") or ""
	local function reply(text)
		player:sendTextMessage(MESSAGE_EVENT_ADVANCE, "[huntcheck] " .. tostring(text))
	end
	if first == "list" then
		reply("\n" .. cmdList(args:match("^list%s+(.+)$")))
		return true
	end
	if first == "tp" then
		local want = args:match("^tp%s+(.+)$")
		if not want then reply("use: !huntcheck tp <parte do nome>") return true end
		reply(cmdTp(want, "@" .. player:getName():gsub(" ", "_")))
		return true
	end
	if first == "probe" then
		local x, y, z = args:match("^probe%s+(%d+),%s*(%d+),%s*(%d+)$")
		reply("\n" .. cmdProbe(x, y, z))
		return true
	end
	if first == "scan" then
		local r = args:match("^scan%s+(%d+)")
		reply("\n" .. cmdScan(r, "@" .. player:getName():gsub(" ", "_")))
		return true
	end
	if first == "exp" then reply("\n" .. cmdExp(args:match("^exp%s+(.+)$") or "")) return true end
	if first == "mtype" then reply(cmdMtype(args:match("^mtype%s+(.+)$") or "")) return true end
	if first == "scanat" then
		local x, y, z, r = args:match("^scanat%s+(%d+),%s*(%d+),%s*(%d+),?%s*(%d*)")
		reply("\n" .. cmdScanAt(x, y, z, r, "@" .. player:getName():gsub(" ", "_")))
		return true
	end
	if first == "names" then
		local a, b, path = namesReport()
		reply(string.format("names: sem_tipo=%d sem_spawn=%d -> %s", a, b, path))
		return true
	end
	if first == "check" then
		local a, b = args:match("^check%s*(%d*)%s*(%d*)")
		local total, path = staticReport(tonumber(a), tonumber(b))
		reply(string.format("check: %d hunts -> %s", total, path))
		return true
	end
	if first == "test" then
		local a, b = args:match("^test%s*(%d*)%s*(%d*)")
		runTest(player, tonumber(a) or 1, tonumber(b) or 9999)
		reply(string.format("test: iniciado -> %s", RUNTIME_REPORT))
		return true
	end
	reply(string.format("uso: list [filtro] | tp <nome> | probe X,Y,Z | scan [raio] | scanat X,Y,Z [raio] | exp <nome> | mtype <nome> | check [de] [ate] | test [de] [ate] | names | status"))
	return true
end
huntCheck:separator(" ")
huntCheck:groupType("god")
huntCheck:register()
