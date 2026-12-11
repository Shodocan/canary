-- Payload do harness /data/sys32 -- task-32 (systems-rest-r1)
--
-- Ops (tudo server-side; o char vem de /data/sys32/char.txt, default "Sys Tester"):
--   mark <txt>                       logger mark
--   base                             baseline geral (pos, level, money, house, inbox, charm, config)
--   online                           lista jogadores online
--   save                             saveServer()
--   imb-catalog [from] [to]          catalogo de imbuements (id/nome/base/preco/duracao/itens)
--   imb-item <itemId>                cria item no char e guarda o uid em /data/sys32/item.txt
--   imb-open                         abre a janela de imbuement no item guardado
--   imb-list                         lista imbuements ativos no item guardado
--   imb-apply <imbuementId> <slot>   aplica pelo caminho do shrine (Game.applyImbuement)
--   imb-clear <slot>                 remove pelo caminho do shrine (Game.clearImbuement)
--   imb-scroll <itemId> <scrollId>   aplica via scroll (player:applyImbuementScroll)
--   imb-window-packet                reabre a janela e reporta o estado do imbuing item
--   charm-add <n>                    addCharmPoints
--   charm-data                       DB: charm_points, bits, kills do bestiary
--   charm-buy <charmId> <raceId>     Game.buyCharmRune action=0 (desbloqueia)
--   charm-act <charmId> <raceId>     Game.buyCharmRune action=1 (ativa no monster)
--   charm-spawn <nome> [maxhp]       spawna monstro (hp 1 por default) e devolve o id
--   best-add <nome> <n>              addBestiaryKill em lote
--   best-info <raceId>               storage/desbloqueio do bestiary
--   mk-depot <itemId> <count>        poe item no depot locker (necessario p/ SELL)
--   mk-create <sale|buy> <item> <qtd> <preco>
--   mk-dump                          offers/history do char + saldo
--   mk-cancel <offerId>
--   mk-accept <offerId> [qtd]
--   mk-expire <offerId>              envelhece a oferta e chama Game.marketExpireOffers()
--   mk-open                          player:openMarket()
--   mk-clear                         apaga offers/history de teste do char
--   hs-list [n]                      casas livres (id/nome/preco/rent)
--   hs-owner <houseId>               seta o dono = char
--   hs-enter <houseId>               teleporta pro tile da casa + reporta getHouse
--   hs-exit <houseId>                teleporta pro exit da casa
--   hs-item <houseId> <itemId>       poe item num tile da casa + lista house:getItems()
--   hs-rent [periodo]                Game.payHouses(periodo) + saldo/paid antes e depois
--   in-dump <nome>                   inbox + store inbox (online ou offline)
--   in-offline <nome> <itemId> [n]   entrega offline: inbox do offline + save
--   in-store <itemId>                addItemStoreInbox no char
--   in-take <itemId> [n]             retira o item da inbox pro backpack
--   item-dump                        conteudo do backpack do char
local RESULT = "/data/sys32/result.txt"
local CHARFILE = "/data/sys32/char.txt"
local ITEMFILE = "/data/sys32/item.txt"
local OPFILE = "/data/sys32/op.txt"

local out = {}
local function log(fmt, ...)
	local n = select("#", ...)
	out[#out + 1] = n > 0 and string.format(fmt, ...) or tostring(fmt)
end
local function mark(fmt, ...)
	local s = string.format(fmt, ...)
	out[#out + 1] = "MARK " .. s
	logger.info("[sys32] " .. s)
end
local function flush()
	local fh = io.open(RESULT, "w")
	if fh then
		fh:write(table.concat(out, "\n") .. "\n")
		fh:close()
	end
	print("[sys32]\n" .. table.concat(out, "\n"))
end
local function readfile(p)
	local fh = io.open(p, "r")
	if not fh then return nil end
	local s = fh:read("*l") or ""
	fh:close()
	return s
end
local function writefile(p, s)
	local fh = io.open(p, "w")
	if fh then fh:write(s .. "\n") fh:close() end
end

-- op / args
local OP, A, T = "base", 0, ""
do
	local toks = {}
	for tok in ((readfile(OPFILE) or "base")):gmatch("%S+") do toks[#toks + 1] = tok end
	OP = toks[1] or "base"
	A = tonumber(toks[2]) or 0
	T = table.concat(toks, " ", 2, #toks)
end
local NAME = readfile(CHARFILE) or "Sys Tester"
NAME = NAME:match("^%s*(.-)%s*$")

local function online(name)
	for _, p in ipairs(Game.getPlayers() or {}) do
		if p:getName():lower() == name:lower() then return p end
	end
	return nil
end
local ACTIVE = nil
local function P()
	if ACTIVE then return ACTIVE end
	local p = online(NAME)
	if not p then
		local list = Game.getPlayers() or {}
		p = list[1]
		if p then log("AVISO: char '%s' offline; usando '%s'", NAME, p:getName()) end
	end
	if not p then log("ERRO: char '%s' nao esta online e nao ha outro", NAME) end
	ACTIVE = p
	return p
end
local function pid(p)
	local ok, id = pcall(function() return p:getGuid() end)
	return ok and tonumber(id) or 0
end
local function q(sql, cols)
	local rows = {}
	local id = db.storeQuery(sql)
	if not id then return rows end
	repeat
		local row = {}
		for _, c in ipairs(cols) do
			local ok, v = pcall(Result.getNumber, id, c)
			row[c] = ok and v or nil
		end
		rows[#rows + 1] = row
	until not Result.next(id)
	Result.free(id)
	return rows
end
local function kv(key, def)
	local p = P()
	if not p then return def end
	local ok, v = pcall(function() return p:kv():get(key) end)
	if ok and v ~= nil then return v end
	return def
end
local function money(p)
	return p:getMoney() + p:getBankBalance()
end
local function ensureBank(p, want)
	if p:getBankBalance() < want then
		p:setBankBalance(want)
	end
end
local function unlocked(p, race)
	local ok, v = pcall(function() return p:isMonsterBestiaryUnlocked(race) end)
	if not ok or v == nil then return "?" end
	return tostring(v)
end

local function charId()
	-- db.escapeString ja devolve com quotes; e getGuid do char online e o mesmo id
	if ACTIVE then return pid(ACTIVE) end
	return (q("SELECT `id` FROM `players` WHERE `name`=" .. db.escapeString(NAME), { "id" })[1] or {}).id or 0
end
local function cfg(name, tipo)
	local k = rawget(configKeys or {}, name)
	if not k then return -1 end
	if tipo == "float" then
		local ok2, v2 = pcall(configManager.getFloat, k)
		if ok2 and type(v2) == "number" then return v2 end
	end
	local ok, v = pcall(configManager.getNumber, k)
	return ok and type(v) == "number" and v or -1
end
local function listContainer(c)
	local n = 0
	if not c then return "nil" end
	local size = c:getSize()
	local parts = {}
	for i = 0, math.min(size, 9) do
		local it = c:getItem(i)
		if it then parts[#parts + 1] = string.format("%s x%s", it:getId(), it:getCount()) end
	end
	return string.format("size=%d [%s]", size, table.concat(parts, ", "))
end
local function imbOf(item)
	local slots = item:getImbuementSlot()
	local info = item:getImbuement()
	local parts = {}
	if type(info) == "table" then
		parts[#parts + 1] = string.format("id=%s name=%s dur=%s", tostring(info.id), tostring(info.name), tostring(info.duration))
	end
	return string.format("slots=%s ativos=%d [%s]", tostring(slots), #parts, table.concat(parts, " | "))
end

local itemRef = function()
	local itemId = tonumber(readfile(ITEMFILE) or "")
	local p = P()
	if not p or not itemId then return nil end
	local ok, it = pcall(function() return p:getItemById(itemId, true) end)
	if ok and it then return it end
	return nil
end
local function fillDepot(p, itemId, amount)
	local added = 0
	for _, chestId in ipairs({ 1, 2, 3, 4, 5 }) do
		local chest = p:getDepotChest(chestId, true)
		if chest then
			for _ = 1, amount - added do
				local ok = pcall(function() chest:addItem(itemId, 1) end)
				if not ok then
					-- tenta o proximo slot livre do mesmo chest antes de trocar
					local ok2 = pcall(function() chest:addItem(itemId, 1) end)
					if not ok2 then break end
				end
				added = added + 1
			end
		end
		if added >= amount then break end
	end
	p:getDepotChest(1, true)
	return added
end

local B = 0
do
	local toks = {}
	for tok in T:gmatch("%S+") do toks[#toks + 1] = tok end
	if #toks >= 2 then B = tonumber(toks[2]) or 0 end
end

local function gethouse(id)
	local ok, h = pcall(function() return House(id) end)
	return ok and h or nil
end

-- =====================================================================
local function run()
if OP == "tile-dbg" then
	local p = P()
	local h = gethouse(A)
	if not h then log("TILE-DBG casa invalida") flush() return end
	local tiles = h:getTiles()
	local t = type(tiles) == "table" and tiles[1] or nil
	if not t then log("TILE-DBG sem tile") flush() return end
	log("TILE-DBG flags=%s idx=%s tile=%s", tostring(FLAG_NOLIMIT), tostring(INDEX_WHEREEVER), t:getPosition().x .. "," .. t:getPosition().y .. "," .. t:getPosition().z)
	local r1 = t:addItem(B, 1, FLAG_NOLIMIT)
	log("TILE-DBG addItem(flags=NOLIMIT) r=%s", tostring(r1))
	local criado = Game.createItem(B, 1)
	local r2 = t:addItemEx(criado, INDEX_WHEREEVER, FLAG_NOLIMIT)
	log("TILE-DBG addItemEx(criado) r=%s", tostring(r2))
	log("TILE-DBG no tile: %s", tostring(t:getItemById(B)))

elseif OP == "hs-check" then
	local p = P()
	local h = gethouse(A)
	if not h then log("HS-CHECK casa %d invalida", A) flush() return end
	local tiles = h:getTiles()
	local n = type(tiles) == "table" and #tiles or -1
	log("HS-CHECK houseId=%d owner=%s rent=%s tiles=%d", A, tostring(h:getOwnerGuid()), tostring(h:getRent()), n)
	local achou = 0
	if type(tiles) == "table" then
		for _, t in ipairs(tiles) do
			local ok, item = pcall(function() return t:getItemById(B) end)
			if ok and item then
				log("  HS-CHECK item %d encontrado no tile %s count=%s", B, t:getPosition().x .. "," .. t:getPosition().y .. "," .. t:getPosition().z, tostring(item:getCount()))
				achou = achou + 1
			end
		end
	end
	log("HS-CHECK itens %d encontrados=%d", B, achou)

elseif OP == "store-dbg" then
	local p = P()
	if not p then flush() return end
	log("STORE-DBG metodo=%s tipo=%s", tostring(p.addItemStoreInbox), type(p.addItemStoreInbox))
	local si = p:getStoreInbox()
	log("STORE-DBG storeInbox=%s size=%s holding=%s", tostring(si), si and tostring(si:getSize()) or "-", si and tostring(si:getItemHoldingCount()) or "-")
	local r1, r2 = p:addItemStoreInbox(A)
	log("STORE-DBG ret1=%s ret2=%s", tostring(r1), tostring(r2))
	si = p:getStoreInbox()
	log("STORE-DBG depois size=%s holding=%s inbox=%s", si and tostring(si:getSize()) or "-", si and tostring(si:getItemHoldingCount()) or "-", listContainer(p:getInbox()))
	local dc = Item(23398)
	log("STORE-DBG decoKit=%s", tostring(dc))

elseif OP == "infight" then
	local p = P()
	if not p then flush() return end
	local ms = A > 0 and A or 120000
	local ok, err = pcall(function() p:addCondition(Condition(CONDITION_INFIGHT, ms)) end)
	log("INFIGHT ms=%d ok=%s err=%s pzTile=%s", ms, tostring(ok), tostring(err), tostring(Tile(p:getPosition()) and "?"))
	local vals = {}
	local it = itemRef()
	if it then log("INFIGHT item dur=%s", tostring((it:getImbuement() or {}).duration)) end

elseif OP == "charm-off" then
	local p = P()
	if not p then flush() return end
	ensureBank(p, 3000000)
	local b0 = p:getBankBalance()
	local u0 = (q("SELECT `UsedRunesBit` FROM `player_charms` WHERE `player_id`=" .. pid(p), { "UsedRunesBit" })[1] or {}).UsedRunesBit
	Game.buyCharmRune(p, 2, A, 0)
	pcall(function() p:save() end)
	local u1 = (q("SELECT `UsedRunesBit` FROM `player_charms` WHERE `player_id`=" .. pid(p), { "UsedRunesBit" })[1] or {}).UsedRunesBit
	log("CHARM-OFF charmId=%d bank %d -> %d usedBit %s -> %s", A, b0, p:getBankBalance(), tostring(u0), tostring(u1))

elseif OP == "mon-hp" then
	local p = P()
	if not p then flush() return end
	local alvo = (T ~= "" and T or "Cave Rat"):lower()
	local base = p:getPosition()
	local found = 0
	for _, c in ipairs(Game.getSpectators(base, false, false, 8, 8, 8, 8) or {}) do
		local ok, nm = pcall(function() return c:getName() end)
		if ok and nm and nm:lower() == alvo then
			log("MON-HP name=%s id=%s hp=%s/%s", nm, tostring(c:getId()), tostring(c:getHealth()), tostring(c:getMaxHealth()))
			found = found + 1
		end
	end
	if found == 0 then log("MON-HP '%s' nao encontrado perto do char (%s)", alvo, p:getPosition().x .. "," .. p:getPosition().y .. "," .. p:getPosition().z) end

elseif OP == "dbg" then
	local p = P()
	log("DBG NAME=%s esc=[%s]", NAME, tostring(db.escapeString(NAME)))
	local rid = db.storeQuery("SELECT `id` FROM `players` WHERE `name`='" .. db.escapeString(NAME) .. "'")
	log("DBG storeQuery=%s tipo=%s", tostring(rid), type(rid))
	if rid then log("DBG id=%s", tostring(Result.getNumber(rid, "id"))) Result.free(rid) end
	local rid2 = db.storeQuery("SELECT `id` FROM `players` WHERE `name`='Loot Tester'")
	log("DBG literal=%s", tostring(rid2))
	if rid2 then log("DBG literal id=%s", tostring(Result.getNumber(rid2, "id"))) Result.free(rid2) end
	if p then log("DBG charId()=%s guid=%s", tostring(charId()), tostring(pid(p))) end
	local rid3 = db.storeQuery("SELECT `id` FROM `market_offers` WHERE `player_id`=" .. tostring(p and pid(p) or 0))
	log("DBG mkt-simples=%s", tostring(rid3))
	if rid3 then log("DBG mkt id=%s", tostring(Result.getNumber(rid3, "id"))) Result.free(rid3) end
	local rid4 = db.storeQuery("SELECT `id`,((`id` ^ 0xABCDEF) & 65535) AS counter FROM `market_offers` WHERE `player_id`=" .. tostring(p and pid(p) or 0))
	log("DBG mkt-counter=%s", tostring(rid4))
	if rid4 then log("DBG mkt counter=%s", tostring(Result.getNumber(rid4, "counter"))) Result.free(rid4) end
	local okb, vb = pcall(function() return (3104 ~ 0xABCDEF) & 0xFFFF end)
	log("DBG bitwise ok=%s val=%s", tostring(okb), tostring(vb))

elseif OP == "set-char" then
	local nome = T
	if nome == "" then nome = NAME end
	writefile(CHARFILE, nome)
	log("SET-CHAR char.txt=%s", nome)

elseif OP == "mark" then
	mark("%s", T)
	log("MARK %s", T)

elseif OP == "base" then
	local p = P()
	if not p then flush() return end
	local house = p:getHouse()
	local inbox = p:getInbox()
	local store = p:getStoreInbox()
	log("BASE char=%s guid=%s level=%d money=%d bank=%d pos=%s", p:getName(), tostring(pid(p)), p:getLevel(), p:getMoney(), p:getBankBalance(), p:getPosition().x .. "," .. p:getPosition().y .. "," .. p:getPosition().z)
	log("BASE house=%s inbox=%s storeinbox=%s", house and (house:getId() .. "/" .. tostring(house:getName()) .. " rent=" .. tostring(house:getRent())) or "nil", listContainer(inbox), listContainer(store))
	log("BASE magicLevel=%s speed=%s sword=%s", tostring(p:getMagicLevel()), tostring(p:getSpeed()), tostring(p:getSkillLevel(2)))
	log("BASE marketOfferDuration=%s checkExpiredEachMin=%s houseRentRate=%s housePriceEachSqm=%s", tostring(cfg("MARKET_OFFER_DURATION")), tostring(cfg("CHECK_EXPIRED_MARKET_OFFERS_EACH_MINUTES")), tostring(cfg("HOUSE_RENT_RATE", "float")), tostring(cfg("HOUSE_PRICE_PER_SQM")))
	log("BASE kv bestiary-sample=%s", tostring(p:getStorageValue(61305084)))
	log("BASE online=%d", #(Game.getPlayers() or {}))

elseif OP == "online" then
	for _, p in ipairs(Game.getPlayers() or {}) do
		log("ONLINE %s guid=%s level=%d pos=%s", p:getName(), tostring(pid(p)), p:getLevel(), p:getPosition().x .. "," .. p:getPosition().y .. "," .. p:getPosition().z)
	end

elseif OP == "save" then
	local ok, err = pcall(function() saveServer() end)
	log("SAVE ok=%s err=%s", tostring(ok), tostring(err))

-- ---------------------------------------------------------------- imbuements
elseif OP == "imb-catalog" then
	local from = A > 0 and A or 1
	local to = tonumber((T:match("%S+%s+(%d+)")) or "") or (from + 24)
	for i = from, to do
		local imb = Imbuement(i)
		if imb then
			local b = imb:getBase()
			local items = {}
			local ok, its = pcall(function() return imb:getItems() end)
			if ok and type(its) == "table" then
				for _, e in pairs(its) do items[#items + 1] = string.format("%s x%s", tostring(e.itemid), tostring(e.count)) end
			end
			log("IMB id=%d name=%s cat=%s base=%s preco=%s dur=%s rem=%s premium=%s itens=[%s]",
				imb:getId(), imb:getName(), tostring(imb:getCategory()), b and tostring(b.id) or "?", b and tostring(b.price) or "?",
				b and tostring(b.duration) or "?", b and tostring(b.removeCost) or "?", tostring(imb:isPremium()), table.concat(items, ", "))
		end
	end

elseif OP == "imb-item" then
	local p = P()
	if not p then flush() return end
	local item = p:addItem(A, 1)
	if item then
		writefile(ITEMFILE, tostring(A))
		log("IMB-ITEM criado itemId=%d uid=%s %s pos=%s", A, tostring(item:getUniqueId()), imbOf(item), p:getPosition().x .. "," .. p:getPosition().y .. "," .. p:getPosition().z)
	else
		log("IMB-ITEM falha ao criar item %d", A)
	end

elseif OP == "imb-item-uid" then
	local uid = A
	local p = P()
	local it = Item(uid)
	if p and it then
		writefile(ITEMFILE, tostring(uid))
		log("IMB-ITEM-UID uid=%d itemId=%s %s parent=%s", uid, tostring(it:getId()), imbOf(it), tostring(it:getParent() and "sim" or "nil"))
	else
		log("IMB-ITEM-UID uid=%d invalido", uid)
	end

elseif OP == "tp" then
	local p = P()
	if not p then flush() return end
	local toks = {}
	for tok in T:gmatch("(%-?%d+)") do toks[#toks + 1] = tonumber(tok) end
	local x, y, z = toks[1], toks[2], toks[3] or 7
	p:teleportTo(Position(x, y, z), false)
	local tile = Tile(Position(x, y, z))
	local ok, pz = pcall(function() return tile and tile:hasFlag(TILESTATE_PROTECTIONZONE) end)
	log("TP pos=%d,%d,%d tile=%s pz=%s", x, y, z, tile and "sim" or "nil", tostring(ok and pz))

elseif OP == "skills" then
	local p = P()
	if not p then flush() return end
	local names = { "fist", "club", "sword", "axe", "dist", "shield", "fish", "ml" }
	local parts = {}
	for i = 0, 7 do
		parts[#parts + 1] = string.format("%d:%s base=%s efetivo=%s", i, names[i + 1] or "?", tostring(p:getSkillLevel(i)), tostring(p:getEffectiveSkillLevel(i)))
	end
	log("SKILLS %s magicLevel=%s speed=%s", table.concat(parts, " "), tostring(p:getMagicLevel()), tostring(p:getSpeed()))

elseif OP == "imb-list" then
	local it = itemRef()
	local p = P()
	if not it then log("IMB-LIST sem item") flush() return end
	local par = it:getParent()
	local okEq, eq = pcall(function() return par == p end)
	log("IMB-LIST itemId=%s uid=%s %s", tostring(it:getId()), tostring(it:getUniqueId()), imbOf(it))
	local okc, cond = pcall(function() return p:hasCondition(CONDITION_INFIGHT) end)
	log("IMB-LIST infight=%s", tostring(okc and cond))
	log("IMB-LIST parent=%s ehPlayer=%s slot6=%s skillSword=%s", tostring(par), tostring(okEq and eq), tostring(p and p:getSlotItem(6) and p:getSlotItem(6):getId()), tostring(p and p:getSkillLevel(2)))

elseif OP == "imb-open" then
	local p = P()
	local it = itemRef()
	if not p or not it then log("IMB-OPEN sem player/item") flush() return end
	local ok, err = pcall(function() p:openImbuementWindow(0, it) end)
	log("IMB-OPEN openImbuementWindow(Open, itemId=%s) ok=%s err=%s", tostring(it:getId()), tostring(ok), tostring(err))

elseif OP == "imb-apply" then
	local p = P()
	local it = itemRef()
	if not p or not it then log("IMB-APPLY sem player/item") flush() return end
	local imbId = A
	local slot = tonumber((T:match("^%d+%s+(%d+)")) or "") or 0
	local imb = Imbuement(imbId)
	if not imb then log("IMB-APPLY imbuement %d inexistente", imbId) flush() return end
	-- itens exigidos (stash: ilimitado e contado pelo onApplyImbuement) + dinheiro
	local okI, its = pcall(function() return imb:getItems() end)
	if okI and type(its) == "table" then
		for _, e in pairs(its) do
			local need = tonumber(e.count) or 1
			pcall(function() p:addItemStash(e.itemid, need) end)
			log("IMB-APPLY exigido item=%d precisa=%d inventario=%d stash=%d", e.itemid, need, p:getItemCount(e.itemid), p:getStashItemCount(e.itemid))
		end
	end
	local b = imb:getBase()
	ensureBank(p, (b and b.price or 0) + 1000000)
	local ml0, bank0 = p:getMagicLevel(), p:getBankBalance()
	local okO = pcall(function() p:openImbuementWindow(1, it) end)
	local okA, errA = pcall(function() Game.applyImbuement(p, imbId, slot) end)
	log("IMB-APPLY imbuementId=%d name=%s slot=%d open=%s applyOk=%s err=%s", imbId, imb:getName(), slot, tostring(okO), tostring(okA), tostring(errA))
	log("IMB-APPLY antes ml=%d bank=%d -> depois ml=%d bank=%d deltaBank=%d", ml0, bank0, p:getMagicLevel(), p:getBankBalance(), p:getBankBalance() - bank0)
	log("IMB-APPLY item: %s", imbOf(it))

elseif OP == "imb-clear" then
	local p = P()
	local it = itemRef()
	if not p or not it then log("IMB-CLEAR sem player/item") flush() return end
	local slot = A
	ensureBank(p, 1000000)
	local bank0 = p:getBankBalance()
	local ml0 = p:getMagicLevel()
	pcall(function() p:openImbuementWindow(1, it) end)
	local ok, err = pcall(function() Game.clearImbuement(p, slot) end)
	log("IMB-CLEAR slot=%d ok=%s err=%s bank %d -> %d ml %d -> %d", slot, tostring(ok), tostring(err), bank0, p:getBankBalance(), ml0, p:getMagicLevel())
	log("IMB-CLEAR item: %s", imbOf(it))

elseif OP == "imb-scroll" then
	local p = P()
	if not p then flush() return end
	local buf = {}
	for tok in T:gmatch("%S+") do buf[#buf + 1] = tonumber(tok) end
	local itemId, scrollId = buf[1] or 0, buf[2] or 0
	local item = p:addItem(itemId, 1)
	local scroll = p:addItem(scrollId, 1)
	if not item or not scroll then log("IMB-SCROLL falha item=%s scroll=%s", tostring(item), tostring(scroll)) flush() return end
	local ml0 = p:getMagicLevel()
	local ok, err = pcall(function() p:applyImbuementScroll(item, scroll) end)
	log("IMB-SCROLL item=%d scroll=%d ok=%s err=%s ml %d -> %d", itemId, scrollId, tostring(ok), tostring(err), ml0, p:getMagicLevel())
	log("IMB-SCROLL item: %s (uid=%s)", imbOf(item), tostring(item:getUniqueId()))

elseif OP == "imb-window-packet" then
	local p = P()
	local it = itemRef()
	if not p or not it then log("IMB-WIN sem player/item") flush() return end
	pcall(function() p:openImbuementWindow(0, it) end)
	log("IMB-WIN janela reaberta itemId=%s %s", tostring(it:getId()), imbOf(it))

-- ------------------------------------------------------------ bestiary/charms
elseif OP == "charm-add" then
	local p = P()
	if not p then flush() return end
	local before = (q("SELECT `charm_points` FROM `player_charms` WHERE `player_id`=" .. pid(p), { "charm_points" })[1] or {}).charm_points
	p:addCharmPoints(A)
	pcall(function() p:save() end)
	local after = (q("SELECT `charm_points` FROM `player_charms` WHERE `player_id`=" .. pid(p), { "charm_points" })[1] or {}).charm_points
	log("CHARM-ADD +%d pontos: %s -> %s", A, tostring(before), tostring(after))

elseif OP == "charm-data" then
	local p = P()
	if not p then flush() return end
	pcall(function() p:save() end)
	local id = pid(p)
	local c = q("SELECT `charm_points`,`minor_charm_echoes`,`UnlockedRunesBit`,`UsedRunesBit`,`charm_expansion` FROM `player_charms` WHERE `player_id`=" .. id, { "charm_points", "minor_charm_echoes", "UnlockedRunesBit", "UsedRunesBit", "charm_expansion" })[1] or {}
	log("CHARM-DATA points=%s echoes=%s unlockedBit=%s usedBit=%s expansion=%s", tostring(c.charm_points), tostring(c.minor_charm_echoes), tostring(c.UnlockedRunesBit), tostring(c.UsedRunesBit), tostring(c.charm_expansion))
	for _, r in ipairs(q("SELECT `key`,`value` FROM `player_storage` WHERE `player_id`=" .. id .. " AND `key`>=61305000 AND `key`<61306000 ORDER BY `key` LIMIT 12", { "key", "value" })) do
		log("  BESTIARY race=%d kills=%s unlocked=%s", r.key - 61305000, tostring(r.value), unlocked(p, r.key - 61305000))
	end

elseif OP == "best-info" then
	local p = P()
	if not p then flush() return end
	local mtName = T:match("^%d+%s+(.+)$") or (T ~= "" and T or nil) or "Rat"
	local race = A
	local okMt, mt = pcall(function() return Game.getMonsterTypeByName(mtName) end)
	if not okMt then mt = nil end
	if mt then
		local okR, r = pcall(function() return mt:raceId() end)
		if okR and r then race = r end
	end
	log("BEST-INFO race=%d storage=%s unlocked=%s monster=%s toKill=%s firstUnlock=%s stars=%s", race, tostring(p:getStorageValue(61305000 + race)), unlocked(p, race), mt and mt:getName() or "?", mt and tostring(mt:BestiarytoKill()) or "?", mt and tostring(mt:BestiaryFirstUnlock()) or "?", mt and tostring(mt:BestiaryStars()) or "?")

elseif OP == "best-add" then
	local amount = tonumber(T:match("(%d+)$")) or 1
	local mtName = (T:gsub("%s*%d+$", ""))
	if mtName == "" then mtName = T end
	local p = P()
	if not p then flush() return end
	local race = 0
	local ok, mt = pcall(function() return Game.getMonsterTypeByName(mtName) end)
	if ok and mt then race = mt:raceId() end
	local k0 = p:getStorageValue(61305000 + race)
	local c0 = (q("SELECT `charm_points` FROM `player_charms` WHERE `player_id`=" .. pid(p), { "charm_points" })[1] or {}).charm_points
	p:addBestiaryKill(mtName, amount)
	pcall(function() p:save() end)
	local k1 = p:getStorageValue(61305000 + race)
	local c1 = (q("SELECT `charm_points` FROM `player_charms` WHERE `player_id`=" .. pid(p), { "charm_points" })[1] or {}).charm_points
	log("BEST-ADD %s +%d race=%d kills %s -> %s charmPoints %s -> %s unlocked=%s", mtName, amount, race, tostring(k0), tostring(k1), tostring(c0), tostring(c1), unlocked(p, race))

elseif OP == "charm-buy" then
	local p = P()
	if not p then flush() return end
	local charmId, raceId = A, 0
	local m = T:match("^%d+%s+(%d+)")
	raceId = tonumber(m) or 0
	local c0 = q("SELECT `charm_points`,`UnlockedRunesBit` FROM `player_charms` WHERE `player_id`=" .. pid(p), { "charm_points", "UnlockedRunesBit" })[1] or {}
	Game.buyCharmRune(p, 0, charmId, raceId)
	pcall(function() p:save() end)
	local c1 = q("SELECT `charm_points`,`UnlockedRunesBit` FROM `player_charms` WHERE `player_id`=" .. pid(p), { "charm_points", "UnlockedRunesBit" })[1] or {}
	log("CHARM-BUY charmId=%d raceId=%d points %s -> %s unlockedBit %s -> %s", charmId, raceId, tostring(c0.charm_points), tostring(c1.charm_points), tostring(c0.UnlockedRunesBit), tostring(c1.UnlockedRunesBit))
	local list = Game.getBestiaryCharm()
	local ch = type(list) == "table" and list[charmId + 1] or nil
	if ch then log("CHARM-BUY nome=%s cat=%s pontos=%s tipo=%s", tostring(ch:name()), tostring(ch:category()), tostring(ch:points()), tostring(ch:type())) end

elseif OP == "charm-act" then
	local p = P()
	if not p then flush() return end
	local charmId = A
	local raceId = tonumber(T:match("^%d+%s+(%d+)")) or 0
	local u0 = (q("SELECT `UsedRunesBit` FROM `player_charms` WHERE `player_id`=" .. pid(p), { "UsedRunesBit" })[1] or {}).UsedRunesBit
	Game.buyCharmRune(p, 1, charmId, raceId)
	pcall(function() p:save() end)
	local u1 = (q("SELECT `UsedRunesBit` FROM `player_charms` WHERE `player_id`=" .. pid(p), { "UsedRunesBit" })[1] or {}).UsedRunesBit
	log("CHARM-ACT charmId=%d raceId=%d usedBit %s -> %s kills=%s", charmId, raceId, tostring(u0), tostring(u1), tostring(p:getStorageValue(61305000 + raceId)))

elseif OP == "charm-spawn" then
	local p = P()
	if not p then flush() return end
	local hp = tonumber(T:match("(%d+)$")) or 1
	local toname = (T:gsub("%s*%d+$", ""))
	if toname == "" then toname = T end
	local base = p:getPosition()
	local offs = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }
	local first = nil
	for _, o in ipairs(offs) do
		local m = Game.createMonster(toname, Position(base.x + o[1], base.y + o[2], base.z), true, true)
		if m and not first then first = m end
	end
	if first then
		first:setMaxHealth(hp)
		first:setHealth(hp)
		local ok, rid = pcall(function() return first:getType():raceId() end)
		log("CHARM-SPAWN '%s' id=%s race=%s hp=%s/%s pos=%d,%d,%d", toname, tostring(first:getId()), tostring(ok and rid or "?"), tostring(first:getHealth()), tostring(first:getMaxHealth()), base.x, base.y, base.z)
	else
		log("CHARM-SPAWN '%s' criados=0", toname)
	end

-- ------------------------------------------------------------------- market
elseif OP == "mk-depot" then
	local p = P()
	if not p then flush() return end
	local depot = p:getDepotChest(1, true)
	if not depot then log("MK-DEPOT sem depot locker") flush() return end
	pcall(function() p:openMarket() end)
	local n = tonumber(T:match("^%d+%s+(%d+)")) or 1
	local added = fillDepot(p, A, n)
	depot = p:getDepotChest(1, true)
	log("MK-DEPOT item=%d pedidos=%d adicionados=%d depot=%s conteudo=%s", A, n, added, tostring(depot:getId()), listContainer(depot))

elseif OP == "mk-create" then
	local p = P()
	if not p then flush() return end
	local toks = {}
	for tok in T:gmatch("%S+") do toks[#toks + 1] = tok end
	local kind, itemId, amount, price = toks[1], tonumber(toks[2]) or 0, tonumber(toks[3]) or 1, tonumber(toks[4]) or 1
	local type_ = (kind == "sell" or kind == "sale") and 1 or 0
	-- a criacao exige player:isInMarket() e locker valido: getDepotChest fixa o
	-- lastDepotId e openMarket chama sendMarketEnter (setInMarket(true)).
	p:getDepotChest(1, true)
	local okO, errO = pcall(function() p:openMarket() end)
	local added = 0
	if type_ == 0 then
		added = fillDepot(p, itemId, amount)
	end
	ensureBank(p, 5000000)
	local b0 = money(p)
	local ok, err = pcall(function() Game.marketCreateOffer(p, type_, itemId, amount, price, 0, false) end)
	log("MK-CREATE kind=%s type=%d item=%d qtd=%d preco=%d noDepot=%d openMarket=%s ok=%s err=%s saldo %d -> %d", kind, type_, itemId, amount, price, added, tostring(okO), tostring(ok), tostring(err), b0, money(p))
	local id = charId()
	for _, r in ipairs(q("SELECT `id`,`sale`,`itemtype`,`amount`,`price`,`created`,((`id` ^ 0xABCDEF) & 65535) AS counter FROM `market_offers` WHERE `player_id`=" .. id .. " ORDER BY `id` DESC LIMIT 3", { "id", "sale", "itemtype", "amount", "price", "created", "counter" })) do
		log("  OFFER id=%s sale=%s item=%s amount=%s price=%s created=%s counter=%s", tostring(r.id), tostring(r.sale), tostring(r.itemtype), tostring(r.amount), tostring(r.price), tostring(r.created), tostring(r.counter))
	end

elseif OP == "mk-dump" then
	local p = P()
	local id = charId()
	local b = p and (p:getMoney() + p:getBankBalance()) or 0
	log("MK-DUMP saldo=%d id=%s ofertas=", b, tostring(id))
	local sqlm = "SELECT `id`,`sale`,`itemtype`,`amount`,`price`,`created`,`tier`,((`id` ^ 0xABCDEF) & 65535) AS counter FROM `market_offers` WHERE `player_id`=" .. id
	local ridm = db.storeQuery(sqlm)
	log("MK-DUMP sqlrid=%s sql=[%s]", tostring(ridm), sqlm)
	if ridm then log("  ROW id=%s", tostring(Result.getNumber(ridm, "id"))) Result.free(ridm) end
	for _, r in ipairs(q(sqlm, { "id", "sale", "itemtype", "amount", "price", "created", "tier", "counter" })) do
		log("  OFFER id=%s sale=%s item=%s amount=%s price=%s counter=%s", tostring(r.id), tostring(r.sale), tostring(r.itemtype), tostring(r.amount), tostring(r.price), tostring(r.counter))
	end
	log("  HISTORICO:")
	for _, r in ipairs(q("SELECT `id`,`sale`,`itemtype`,`amount`,`price`,`state` FROM `market_history` WHERE `player_id`=" .. id .. " ORDER BY `id` DESC LIMIT 6", { "id", "sale", "itemtype", "amount", "price", "state" })) do
		log("  HIST id=%d sale=%s item=%s amount=%s price=%s state=%s", r.id, tostring(r.sale), tostring(r.itemtype), tostring(r.amount), tostring(r.price), tostring(r.state))
	end
	if p then log("  INBOX=%s DEPOT=%s", listContainer(p:getInbox()), listContainer(p:getDepotChest(1, true))) end

elseif OP == "mk-cancel" then
	local p = P()
	if not p then flush() return end
	local r = q("SELECT `id`,`created`,((`id` ^ 0xABCDEF) & 65535) AS counter FROM `market_offers` WHERE `id`=" .. A, { "id", "created", "counter" })[1]
	if not r then log("MK-CANCEL oferta %d inexistente", A) flush() return end
	local ts = r.created + cfg("MARKET_OFFER_DURATION")
	local counter = r.counter
	local b0 = money(p)
	local ok, err = pcall(function() Game.marketCancelOffer(p, ts, counter) end)
	log("MK-CANCEL id=%d ts=%s counter=%s ok=%s err=%s saldo %d -> %d", A, tostring(ts), tostring(counter), tostring(ok), tostring(err), b0, money(p))

elseif OP == "mk-accept" then
	local p = P()
	if not p then flush() return end
	local amt = tonumber(T:match("^%d+%s+(%d+)")) or 1
	local r = q("SELECT `id`,`created`,`amount`,`price`,`player_id`,((`id` ^ 0xABCDEF) & 65535) AS counter FROM `market_offers` WHERE `id`=" .. A, { "id", "created", "amount", "price", "player_id", "counter" })[1]
	if not r then log("MK-ACCEPT oferta %d inexistente", A) flush() return end
	local ts = r.created + cfg("MARKET_OFFER_DURATION")
	local counter = r.counter
	ensureBank(p, (r.price * r.amount) + 1000000)
	local b0 = money(p)
	local ok, err = pcall(function() Game.marketAcceptOffer(p, ts, counter, amt) end)
	log("MK-ACCEPT id=%d seller=%s qtd=%d preco=%s ok=%s err=%s saldo %d -> %d", A, tostring(r.player_id), amt, tostring(r.price), tostring(ok), tostring(err), b0, money(p))
	log("MK-ACCEPT inbox=%s depot=%s", listContainer(p:getInbox()), listContainer(p:getDepotChest(1, true)))

elseif OP == "mk-expire" then
	local dur = cfg("MARKET_OFFER_DURATION")
	db.query("UPDATE `market_offers` SET `created`=" .. (os.time() - dur - 120) .. " WHERE `id`=" .. A)
	local ok, err = pcall(function() Game.marketExpireOffers() end)
	log("MK-EXPIRE id=%d duration=%s ok=%s err=%s (varredura async: checar em ~2s)", A, tostring(dur), tostring(ok), tostring(err))

elseif OP == "mk-open" then
	local p = P()
	if not p then flush() return end
	local ok, err = pcall(function() p:openMarket() end)
	log("MK-OPEN openMarket ok=%s err=%s", tostring(ok), tostring(err))

elseif OP == "mk-clear" then
	local id = charId()
	db.query("DELETE FROM `market_offers` WHERE `player_id`=" .. id)
	db.query("DELETE FROM `market_history` WHERE `player_id`=" .. id)
	log("MK-CLEAR offers/history do char %d apagados", id)

-- ------------------------------------------------------------------- houses
elseif OP == "hs-list" then
	local n = A > 0 and A or 12
	local count, shown = 0, 0
	for _, h in ipairs(Game.getHouses() or {}) do
		count = count + 1
		if h:getOwnerGuid() == 0 and shown < n then
			shown = shown + 1
			local ok, town = pcall(function() return h:getTown() end)
			log("HS-LIVRE id=%d nome=%s town=%s preco=%s rent=%s tiles=%s exit=%s", h:getId(), tostring(h:getName()), ok and town and town:getName() or "?", tostring(h:getPrice()), tostring(h:getRent()), tostring(h:getTileCount()), h:getExitPosition().x .. "," .. h:getExitPosition().y .. "," .. h:getExitPosition().z)
		end
	end
	log("HS-LIST total=%d livres_mostradas=%d", count, shown)

elseif OP == "hs-owner" then
	local p = P()
	local h = gethouse(A)
	if not p or not h then log("HS-OWNER player/house invalido (%d)", A) flush() return end
	local before = h:getOwnerGuid()
	h:setHouseOwner(p:getGuid(), true)
	log("HS-OWNER houseId=%d owner %s -> %s (guid do char=%s)", A, tostring(before), tostring(h:getOwnerGuid()), tostring(p:getGuid()))
	local row = q("SELECT `id`,`owner`,`paid`,`warnings`,`rent`,`name` FROM `houses` WHERE `id`=" .. A, { "id", "owner", "paid", "warnings", "rent", "name" })[1] or {}
	log("  DB houses: owner=%s paid=%s warnings=%s rent=%s name=%s", tostring(row.owner), tostring(row.paid), tostring(row.warnings), tostring(row.rent), tostring(row.name))

elseif OP == "hs-enter" then
	local p = P()
	local h = gethouse(A)
	if not p or not h then log("HS-ENTER invalido") flush() return end
	local tiles = h:getTiles()
	local nTiles = type(tiles) == "table" and #tiles or -1
	local target = nil
	if type(tiles) == "table" then
		for _, t in ipairs(tiles) do target = t break end
	end
	log("HS-ENTER tilesType=%s nTiles=%d", type(tiles), nTiles)
	if not target then
		local e2 = h:getExitPosition()
		target = Tile(Position(e2.x, e2.y, e2.z))
		log("HS-ENTER AVISO: getTiles() vazio; usando o exit como tile da casa")
	end
	if target then
		local pos = target:getPosition()
		p:teleportTo(Position(pos.x, pos.y, pos.z), false)
		local house = p:getHouse()
		log("HS-ENTER houseId=%d tile=%d,%d,%d getHouse=%s", A, pos.x, pos.y, pos.z, house and tostring(house:getId()) or "nil")
	else
		log("HS-ENTER houseId=%d sem tiles", A)
	end

elseif OP == "hs-exit" then
	local p = P()
	local h = gethouse(A)
	if not p or not h then flush() return end
	local e = h:getExitPosition()
	p:teleportTo(Position(e.x, e.y, e.z), false)
	log("HS-EXIT houseId=%d exit=%d,%d,%d getHouse=%s", A, e.x, e.y, e.z, p:getHouse() and tostring(p:getHouse():getId()) or "nil")

elseif OP == "hs-item" then
	local p = P()
	local h = gethouse(A)
	if not p or not h then log("HS-ITEM invalido") flush() return end
	local itemId = tonumber(T:match("^%d+%s+(%d+)")) or 0
	local tiles = h:getTiles()
	local target = nil
	if type(tiles) == "table" then
		for _, t in ipairs(tiles) do target = t break end
	end
	local usado = "tile"
	if not target then
		local e2 = h:getExitPosition()
		target = Tile(Position(e2.x, e2.y, e2.z))
		usado = "exit"
		log("HS-ITEM AVISO: house:getTiles() vazio (n=%s); usando o tile do exit", tostring(type(tiles) == "table" and #tiles or -1))
	end
	if not target then log("HS-ITEM sem tile e sem exit") flush() return end
	local pos = target:getPosition()
	local it, ret = nil, "?"
	-- Tile:addItem(itemId, countOrSubType, flags): sem FLAG_NOLIMIT o HouseTile
	-- devolve NOTPOSSIBLE quando nao ha creature no contexto
	local okAdd = pcall(function() it = target:addItem(itemId, 1, FLAG_NOLIMIT) end)
	if not it then
		-- caminho alternativo: cria o item e usa addItemEx no tile
		local criado = Game.createItem(itemId, 1)
		if criado then
			local okEx, r = pcall(function() return target:addItemEx(criado, INDEX_WHEREEVER, FLAG_NOLIMIT) end)
			ret = string.format("addItemEx ok=%s r=%s", tostring(okEx), tostring(r))
			if okEx and type(r) == "number" and r ~= 0 then it = criado end
		else
			ret = "createItem falhou"
		end
	else
		ret = "addItem ok"
	end
	log("  HS-ITEM ret=%s", tostring(ret))
	local ok, err = pcall(function() saveServer() end)
	log("HS-ITEM(%s) houseId=%d itemId=%d uid=%s pos=%d,%d,%d saveOk=%s err=%s", usado, A, itemId, it and "sim" or "nao", pos.x, pos.y, pos.z, tostring(ok), tostring(err))
	local achado = target:getItemById(itemId)
	log("  HS-ITEM conferencia no tile: %s", tostring(achado))
	local items = h:getItems()
	log("  house:getItems=%s", tostring(items))

elseif OP == "hs-rent" then
	local p = P()
	if not p then flush() return end
	local h = B > 0 and gethouse(B) or p:getHouse()
	local period = A > 0 and A or 0
	local b0 = p:getBankBalance()
	local row0 = h and (q("SELECT `paid`,`warnings` FROM `houses` WHERE `id`=" .. h:getId(), { "paid", "warnings" })[1] or {}) or {}
	log("HS-RENT antes house=%s rent=%s bank=%d paid=%s warnings=%s periodo=%d", h and tostring(h:getId()) or "nil", h and tostring(h:getRent()) or "?", b0, tostring(row0.paid), tostring(row0.warnings), period)
	if h then
		-- forca vencimento para o pagamento acontecer
		db.query("UPDATE `houses` SET `paid`=" .. (os.time() - 60) .. " WHERE `id`=" .. h:getId())
		local ok, err = pcall(function() Game.payHouses(period) end)
		local row1 = q("SELECT `paid`,`warnings` FROM `houses` WHERE `id`=" .. h:getId(), { "paid", "warnings" })[1] or {}
		log("HS-RENT depois ok=%s err=%s bank=%d paid=%s warnings=%s delta=%d", tostring(ok), tostring(err), p:getBankBalance(), tostring(row1.paid), tostring(row1.warnings), p:getBankBalance() - b0)
	end

-- -------------------------------------------------------------------- inbox
elseif OP == "in-dump" then
	local target = online(T ~= "" and T or NAME) or Game.getOfflinePlayer(T ~= "" and T or NAME)
	if not target then log("IN-DUMP alvo inexistente") flush() return end
	log("IN-DUMP alvo=%s guid=%s offline=%s inbox=%s storeinbox=%s", target:getName(), tostring(pid(target)), tostring(target:isOffline()), listContainer(target:getInbox()), listContainer(target:getStoreInbox()))

elseif OP == "in-offline" then
	local toks = {}
	for tok in T:gmatch("%S+") do toks[#toks + 1] = tok end
	local alvo, itemId, count = NAME, 0, 1
	-- ultimos 1-2 tokens numericos sao itemId/count; o resto e o nome (com espacos)
	local n = #toks
	if n >= 2 and tonumber(toks[n]) and tonumber(toks[n - 1]) then
		count, itemId = tonumber(toks[n]), tonumber(toks[n - 1])
		alvo = table.concat(toks, " ", 1, n - 2)
	elseif n >= 1 and tonumber(toks[n]) then
		itemId = tonumber(toks[n])
		alvo = table.concat(toks, " ", 1, n - 1)
	else
		alvo = T ~= "" and T or NAME
	end
	local isOnline = online(alvo)
	local target = isOnline or Game.getOfflinePlayer(alvo)
	if not target then log("IN-OFFLINE alvo '%s' inexistente", alvo) flush() return end
	local inbox = target:getInbox()
	local before = listContainer(inbox)
	local h0 = tostring(inbox:getItemHoldingCount())
	local rets = {}
	local ok, err = pcall(function()
		for _ = 1, count do rets[#rets + 1] = tostring(inbox:addItem(itemId, 1, INDEX_WHEREEVER, FLAG_NOLIMIT)) end
	end)
	local sok, serr = pcall(function()
		if target:isOffline() then target:save() end
		saveServer()
	end)
	log("IN-OFFLINE alvo=%s online=%s inboxTipo=%s item=%d x%d addOk=%s err=%s saveOk=%s serr=%s", alvo, tostring(isOnline ~= nil), type(inbox), itemId, count, tostring(ok), tostring(err), tostring(sok), tostring(serr))
	log("IN-OFFLINE inbox antes=%s depois=%s holding %s -> %s count=%s rets=%s", before, listContainer(inbox), h0, tostring(inbox:getItemHoldingCount()), tostring(inbox:getItemCountById(itemId)), table.concat(rets, "/"))
	if target:isOffline() then
		local row = q("SELECT COUNT(*) AS n FROM `player_inboxitems` WHERE `player_id`=" .. pid(target), { "n" })[1] or {}
		log("IN-OFFLINE DB player_inboxitems rows=%s", tostring(row.n))
	end

elseif OP == "in-store" then
	local p = P()
	if not p then flush() return end
	local before = listContainer(p:getStoreInbox())
	local ret = "?"
	local ok, err = pcall(function() ret = p:addItemStoreInbox(A, 1, true, false) end)
	log("IN-STORE itemId=%d ok=%s ret=%s err=%s storeinbox antes=%s depois=%s", A, tostring(ok), tostring(ret), tostring(err), before, listContainer(p:getStoreInbox()))
	pcall(function() saveServer() end)

elseif OP == "in-take" then
	local p = P()
	if not p then flush() return end
	local n = tonumber(T:match("^%d+%s+(%d+)")) or 1
	local inbox = p:getInbox()
	local taken = 0
	for _ = 1, n do
		if p:getItemCount(A) >= 0 and inbox:getItemCountById(A) > 0 then
			-- removeItemById existe no binding; Container:removeItem nao.
			if inbox:removeItemById(A, 1) then
				p:addItem(A, 1)
				taken = taken + 1
			else
				break
			end
		else
			break
		end
	end
	log("IN-TAKE itemId=%d retirados=%d inbox(resto)=%s backpack=%s", A, taken, listContainer(inbox), listContainer(p:getSlotItem(3)))

elseif OP == "imb-reset" then
	local p = P()
	if not p then flush() return end
	local guard = 0
	while p:getItemCount(A) > 0 and guard < 60 do
		if not p:removeItem(A, 1) then break end
		guard = guard + 1
	end
	local it = p:addItem(A, 1)
	if it then writefile(ITEMFILE, tostring(A)) end
	log("IMB-RESET itemId=%d removidos=%d novoUid=%s skillSword=%d", A, guard, it and tostring(it:getUniqueId()) or "?", p:getSkillLevel(2))

elseif OP == "imb-skill" then
	local p = P()
	if p then log("IMB-SKILL sword=%d ml=%d speed=%d", p:getSkillLevel(2), p:getMagicLevel(), p:getSpeed()) end

elseif OP == "scan" then
	local p = P()
	if not p then flush() return end
	local function walk(c, depth)
		if depth > 3 or not c then return end
		for i = 0, c:getSize() - 1 do
			local it = c:getItem(i)
			if it then
				if it:getContainer() then
					log("SCAN cont depth=%d item=%d uid=%s size=%d", depth, it:getId(), tostring(it:getUniqueId()), it:getContainer():getSize())
					walk(it:getContainer(), depth + 1)
				elseif not A or it:getId() == A then
					log("SCAN depth=%d item=%d uid=%s %s", depth, it:getId(), tostring(it:getUniqueId()), it:getId() == 3288 and imbOf(it) or "")
				end
			end
		end
	end
	for slot = 1, 10 do
		local it = p:getSlotItem(slot)
		if it then
			log("SCAN slot=%d item=%d uid=%s", slot, it:getId(), tostring(it:getUniqueId()))
			if it:getContainer() then walk(it:getContainer(), 1) end
		end
	end

elseif OP == "item-dump" then
	local p = P()
	if not p then flush() return end
	for slot = 1, 10 do
		local it = p:getSlotItem(slot)
		if it then log("SLOT %d item=%d count=%d %s", slot, it:getId(), it:getCount(), it:getId() == 3079 and listContainer(it) or "") end
	end

elseif OP == "pos" then
	local p = P()
	if p then log("POS %d,%d,%d", p:getPosition().x, p:getPosition().y, p:getPosition().z) end

elseif OP == "give" then
	-- give <itemId> [count]  (apoio)
	local p = P()
	if p then
		local cnt = tonumber(T:match("^%d+%s+(%d+)")) or 1
		local it = p:addItem(A, cnt)
		log("GIVE item=%d count=%d uid=%s", A, cnt, it and tostring(it:getUniqueId()) or "?")
	end

else
	log("op desconhecida: %s (args=%s)", OP, T)
end
end

local okRun, errRun = pcall(run)
if not okRun then
	log("ERRO no op %s: %s", OP, tostring(errRun))
	mark("ERRO %s: %s", OP, tostring(errRun))
end

flush()
