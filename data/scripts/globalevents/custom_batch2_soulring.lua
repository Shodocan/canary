-- batch-2 (2026-12-05): anel "Soul of the Solo" (item 52732)
--  1) entrega 1x o anel para os 4 personagens da conta shodocan (1 por classe),
--     uma unica vez por personagem (storage 990010). Offline recebe no proximo login.
--  2) +1000 de capacity (1000 oz; unidade interna do Canary = 1/100 oz) enquanto
--     o anel estiver equipado. O Canary nao tem atributo de cap em item, entao o
--     bonus e aplicado via player:setCapacity(), guardando a capacity BASE (sem
--     bonus) no storage 990001. A base e derivada com getCapacity() - bonus,
--     onde bonus = getCapacity() apos setCapacity(0) (wheel/itens/condicoes).
local ITEM_ID = 52732
local CAP_BONUS = 100000 -- 1000 oz em unidades internas
local STORAGE_CAP_BASE = 990001
local STORAGE_DELIVERED = 990010
local MAX_CAP = 100000000

local TARGET_CHARS = {
	["shodocan"] = "sorcerer",
	["yang kai"] = "royal paladin",
	["alden"] = "druid",
	["billuga"] = "knight",
}

local function ringEquipped(player)
	local item = player:getSlotItem(CONST_SLOT_RING)
	return item ~= nil and item:getId() == ITEM_ID
end

-- deriva a capacity "crua" (campo capacity) descontando bonus (wheel/itens/condicoes)
local function rawCapacity(player)
	local total = player:getCapacity()
	if total >= 4294967295 then
		return nil -- capacity infinita (flag de GM): nao mexe
	end
	player:setCapacity(0)
	local bonus = player:getCapacity()
	player:setCapacity(total - bonus)
	return total - bonus
end

local function applyCapacity(player)
	local base = player:getStorageValue(STORAGE_CAP_BASE)
	if base < 0 or base > MAX_CAP then
		base = rawCapacity(player)
		if not base then
			return
		end
		player:setStorageValue(STORAGE_CAP_BASE, base)
	end
	player:setCapacity(base + CAP_BONUS)
	logger.info("[batch2] capacity {}: base={} -> {} (oz: {} -> {})", player:getName(), base, base + CAP_BONUS,
		math.floor(base / 100), math.floor((base + CAP_BONUS) / 100))
end

local function clearCapacity(player)
	local base = player:getStorageValue(STORAGE_CAP_BASE)
	if base >= 0 and base <= MAX_CAP then
		player:setCapacity(base)
		player:setStorageValue(STORAGE_CAP_BASE, -1)
		logger.info("[batch2] capacity {}: removido +1000 (volta para base={}, {} oz)", player:getName(), base, math.floor(base / 100))
	end
end

local batch2 = GlobalEvent("Batch2SoulRing")

function batch2.onThink(interval, lastExecution)
	for _, player in ipairs(Game.getPlayers()) do
		-- 1) entrega unica do anel (1 por personagem)
		local name = player:getName():lower()
		local vocation = TARGET_CHARS[name]
		if vocation and player:getStorageValue(STORAGE_DELIVERED) < 0 then
			local item = player:addItem(ITEM_ID, 1)
			if item then
				player:setStorageValue(STORAGE_DELIVERED, 1)
				player:sendTextMessage(MESSAGE_EVENT_ADVANCE, "Voce recebeu 1x Soul of the Solo (item god do servidor solo).")
				logger.info("[batch2] Soul of the Solo (52732) entregue para {} ({}), 1x", player:getName(), vocation)
			else
				logger.warn("[batch2] falha ao entregar Soul of the Solo para {} (inventario cheio?)", player:getName())
			end
		end

		-- 2) +1000 de capacity enquanto equipado
		if ringEquipped(player) then
			local base = player:getStorageValue(STORAGE_CAP_BASE)
			if base < 0 or base > MAX_CAP then
				applyCapacity(player)
			end
		elseif player:getStorageValue(STORAGE_CAP_BASE) >= 0 then
			clearCapacity(player)
		end
	end
	return true
end

batch2:interval(1000)
batch2:register()
