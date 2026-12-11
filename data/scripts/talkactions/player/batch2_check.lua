-- batch-2 (2026-12-05): comandos GM de validacao do anel "Soul of the Solo".
-- Nao alteram o jogo, exceto /b2unequip (tira o anel do slot e manda para o inbox).
-- Uso:
--   /b2check [player]     -> loga/cap: anel equipado, capacity, crit efetivo
--   /b2unequip [player]   -> move o anel do slot ring para o inbox do player
local ITEM_ID = 52732

local function resolveTarget(player, param)
	if param and param ~= "" then
		local other = Player(param:trim())
		if other then
			return other
		end
	end
	return player
end

local check = TalkAction("/b2check")
function check.onSay(player, words, param)
	logCommand(player, words, param)
	local target = resolveTarget(player, param)
	logger.info("[b2check] param=[{}] target=[{}]", tostring(param), target:getName())
	local ring = target:getSlotItem(CONST_SLOT_RING)
	local hasRing = ring ~= nil and ring:getId() == ITEM_ID
	local cap = target:getCapacity()
	local critRaw = target:getEffectiveSkillLevel(SKILL_CRITICAL_HIT_CHANCE) or 0
	local critDmgRaw = target:getEffectiveSkillLevel(SKILL_CRITICAL_HIT_DAMAGE) or 0
	local line = string.format(
		"[b2check] %s ring=%s cap=%d critRaw=%d (%.2f%%) critDmgRaw=%d (%.2f%%) storageCapBase=%d",
		target:getName(), tostring(hasRing), cap, critRaw, critRaw / 100, critDmgRaw, critDmgRaw / 100,
		target:getStorageValue(990001))
	logger.info(line)
	player:sendTextMessage(MESSAGE_EVENT_ADVANCE, line)
	return true
end
check:separator(" ")
check:groupType("god")
check:register()

local unequip = TalkAction("/b2unequip")
function unequip.onSay(player, words, param)
	logCommand(player, words, param)
	local target = resolveTarget(player, param)
	logger.info("[b2check] param=[{}] target=[{}]", tostring(param), target:getName())
	local ring = target:getSlotItem(CONST_SLOT_RING)
	if not ring or ring:getId() ~= ITEM_ID then
		player:sendCancelMessage("Sem anel " .. ITEM_ID .. " no slot ring de " .. target:getName())
		return true
	end
	local inbox = target:getInbox()
	if not inbox then
		player:sendCancelMessage("Inbox indisponivel para " .. target:getName())
		return true
	end
	ring:moveTo(inbox)
	logger.info("[b2unequip] anel {} movido do slot ring de {} para o inbox", ITEM_ID, target:getName())
	player:sendTextMessage(MESSAGE_EVENT_ADVANCE, string.format("[b2unequip] anel movido para o inbox de %s.", target:getName()))
	return true
end
unequip:separator(" ")
unequip:groupType("god")
unequip:register()

-- /b2dedupe [player]: garante no maximo 1 anel (52732) no personagem.
-- Mantem o que estiver equipado; remove os extras que estiverem na mochila.
local function countInContainer(container, itemId)
	local n = 0
	for _, item in ipairs(container:getItems()) do
		if item:getId() == itemId then
			n = n + 1
		elseif item:isContainer() then
			n = n + countInContainer(item, itemId)
		end
	end
	return n
end

local function findInContainer(container, itemId, found)
	for _, item in ipairs(container:getItems()) do
		if item:getId() == itemId then
			found[#found + 1] = item
		elseif item:isContainer() then
			findInContainer(item, itemId, found)
		end
	end
	return found
end

local dedupe = TalkAction("/b2dedupe")
function dedupe.onSay(player, words, param)
	logCommand(player, words, param)
	local target = resolveTarget(player, param)
	local backpack = target:getSlotItem(CONST_SLOT_BACKPACK)
	local equipped = target:getSlotItem(CONST_SLOT_RING)
	local equippedRing = equipped ~= nil and equipped:getId() == ITEM_ID
	local inBag = backpack and countInContainer(backpack, ITEM_ID) or 0
	local total = inBag + (equippedRing and 1 or 0)
	local removed = 0
	if total > 1 and backpack then
		local found = findInContainer(backpack, ITEM_ID, {})
		for _, item in ipairs(found) do
			if total - removed <= 1 then
				break
			end
			item:remove()
			removed = removed + 1
		end
	end
	local line = string.format("[b2dedupe] %s antes: equipado=%s mochila=%d total=%d | removidos=%d | agora total=%d",
		target:getName(), tostring(equippedRing), inBag, total, removed, total - removed)
	logger.info(line)
	player:sendTextMessage(MESSAGE_EVENT_ADVANCE, line)
	return true
end
dedupe:separator(" ")
dedupe:groupType("god")
dedupe:register()

-- /b2setcap <valor> [player]: ajusta a capacity BASE e limpa o storage 990001
-- (usado so para validacao em personagem de teste).
local setcap = TalkAction("/b2setcap")
function setcap.onSay(player, words, param)
	logCommand(player, words, param)
	local value, name = param:match("^%s*(%-?%d+)%s*(.-)%s*$")
	value = tonumber(value)
	if not value then
		player:sendCancelMessage("Uso: /b2setcap <valor> [player]")
		return true
	end
	local target = resolveTarget(player, name)
	target:setStorageValue(990001, -1)
	target:setCapacity(value)
	local line = string.format("[b2setcap] %s capacity base definida para %d", target:getName(), value)
	logger.info(line)
	player:sendTextMessage(MESSAGE_EVENT_ADVANCE, line)
	return true
end
setcap:separator(" ")
setcap:groupType("god")
setcap:register()
