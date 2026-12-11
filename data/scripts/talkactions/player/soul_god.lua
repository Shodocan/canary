-- Customizacao (servidor solo): suporte ao item god "Soul of the Solo" (id 52732)
local SOUL_ITEM_ID = 52732

local soulGive = TalkAction("/soulgive")

function soulGive.onSay(player, words, param)
	logCommand(player, words, param)
	local targetName = param
	if not targetName or targetName == "" then
		player:sendCancelMessage("Uso: /soulgive <player>")
		return true
	end
	targetName = targetName:trim()
	local targetPlayer = Player(targetName)
	if not targetPlayer then
		player:sendCancelMessage("Player offline (ou inexistente): " .. targetName)
		return true
	end
	local item = targetPlayer:addItem(SOUL_ITEM_ID, 1)
	if item then
		logger.info("[soul-god] entregue para {} (id {})", targetPlayer:getName(), SOUL_ITEM_ID)
		player:sendTextMessage(MESSAGE_EVENT_ADVANCE, string.format("Soul of the Solo entregue para %s.", targetPlayer:getName()))
		targetPlayer:sendTextMessage(MESSAGE_EVENT_ADVANCE, "Voce recebeu o item god: Soul of the Solo (acessorio de amuleto).")
	else
		player:sendCancelMessage("Falha ao entregar: inventario/backpack cheio?")
	end
	return true
end

soulGive:separator(" ")
soulGive:groupType("god")
soulGive:register()

local soulStats = TalkAction("!soulstats")

function soulStats.onSay(player, words, param)
	local target = player
	if param and param ~= "" and player:getGroup():getAccess() then
		local other = Player(param:trim())
		if other then target = other end
	end
	player:registerEvent("SoulOfTheSoloThink")
	local necklace = target:getSlotItem(CONST_SLOT_RING)
	local equipped = necklace ~= nil and necklace:getId() == SOUL_ITEM_ID
	local critChance = (target:getEffectiveSkillLevel(SKILL_CRITICAL_HIT_CHANCE) or 0) / 100
	local critDamage = (target:getEffectiveSkillLevel(SKILL_CRITICAL_HIT_DAMAGE) or 0) / 100
	local lifeLeech = target:getEffectiveSkillLevel(SKILL_LIFE_LEECH_AMOUNT) or 0
	local manaLeech = target:getEffectiveSkillLevel(SKILL_MANA_LEECH_AMOUNT) or 0
	logger.info("[soul-god] atual HP={}/{} MP={}/{}", target:getHealth(), target:getMaxHealth(), target:getMana(), target:getMaxMana())
	logger.info("[soul-god] stats {} equipado={} maxHP={} maxMP={} crit={} critDmg={} lifeLeech={} manaLeech={}", target:getName(), tostring(equipped), target:getMaxHealth(), target:getMaxMana(), critChance, critDamage, lifeLeech, manaLeech)
	target:sendTextMessage(MESSAGE_EVENT_ADVANCE, string.format("[Soul of the Solo] equipado=%s | maxHP=%d maxMP=%d", tostring(equipped), target:getMaxHealth(), target:getMaxMana()))
	target:sendTextMessage(MESSAGE_EVENT_ADVANCE, string.format("[Soul of the Solo] crit chance=%.2f%% | crit dano=%.2f%% | life leech=%d%% | mana leech=%d%%", critChance, critDamage, lifeLeech, manaLeech))
	return true
end

soulStats:separator(" ")
soulStats:groupType("normal")
soulStats:register()

-- /souleq <player>: coloca o item god direto no slot de amuleto (validacao)
local soulEquip = TalkAction("/souleq")

function soulEquip.onSay(player, words, param)
	logCommand(player, words, param)
	local targetPlayer = Player(param:trim())
	if not targetPlayer then
		player:sendCancelMessage("Player offline: " .. param)
		return true
	end
	local current = targetPlayer:getSlotItem(CONST_SLOT_RING)
	if current and current:getId() ~= SOUL_ITEM_ID then
		logger.info("[soul-god] souleq: removendo necklace antigo id={}", current:getId())
		current:remove()
	end
	local item = targetPlayer:addItem(SOUL_ITEM_ID, 1, false, 1, CONST_SLOT_RING)
	if item then
		logger.info("[soul-god] souleq {} ok (item {} no slot)", targetPlayer:getName(), item:getId())
		player:sendTextMessage(MESSAGE_EVENT_ADVANCE, string.format("Soul of the Solo equipada em %s.", targetPlayer:getName()))
	else
		player:sendCancelMessage("Falha ao equipar.")
	end
	return true
end

soulEquip:separator(" ")
soulEquip:groupType("god")
soulEquip:register()

-- /soulcheck <player>: conta o item no inventario (validacao de entrega)
local function countSoul(container)
	local total = 0
	for _, item in ipairs(container:getItems()) do
		if item:getId() == SOUL_ITEM_ID then
			total = total + item:getCount()
		elseif item:isContainer() then
			total = total + countSoul(item)
		end
	end
	return total
end

local soulCheck = TalkAction("/soulcheck")

function soulCheck.onSay(player, words, param)
	logCommand(player, words, param)
	local targetPlayer = Player(param:trim())
	if not targetPlayer then
		player:sendCancelMessage("Player offline: " .. param)
		return true
	end
	local total = 0
	for slot = CONST_SLOT_HEAD, CONST_SLOT_AMMO do
		local item = targetPlayer:getSlotItem(slot)
		if item then
			if item:getId() == SOUL_ITEM_ID then
				total = total + item:getCount()
			elseif item:isContainer() then
				total = total + countSoul(item)
			end
		end
	end
	logger.info("[soul-god] soulcheck {} -> {} itens (id {})", targetPlayer:getName(), total, SOUL_ITEM_ID)
	player:sendTextMessage(MESSAGE_EVENT_ADVANCE, string.format("[soulcheck] %s possui %d Soul of the Solo (id %d).", targetPlayer:getName(), total, SOUL_ITEM_ID))
	return true
end

soulCheck:separator(" ")
soulCheck:groupType("god")
soulCheck:register()

-- /souladd <itemId> [slotConst]: GM test helper (valida equipamento de itens com crit)
local soulAdd = TalkAction("/souladd")

function soulAdd.onSay(player, words, param)
	logCommand(player, words, param)
	local parts = param:split(" ")
	local itemId = tonumber(parts[1])
	if not itemId then
		player:sendCancelMessage("Uso: /souladd <itemId>")
		return true
	end
	local slot = CONST_SLOT_RING
	if parts[2] == "left" then
		slot = CONST_SLOT_LEFT
	elseif parts[2] == "necklace" then
		slot = CONST_SLOT_NECKLACE
	end
	local item = player:addItem(itemId, 1, false, 1, slot)
	logger.info("[soul-god] souladd item={} slot={} ok={} critAgora={}", itemId, tostring(slot), tostring(item ~= nil), player:getSkillLevel(SKILL_CRITICAL_HIT_CHANCE))
	player:sendTextMessage(MESSAGE_EVENT_ADVANCE, string.format("souladd %d slot=%s ok=%s crit=%d", itemId, tostring(slot), tostring(item ~= nil), player:getSkillLevel(SKILL_CRITICAL_HIT_CHANCE)))
	return true
end

soulAdd:separator(" ")
soulAdd:groupType("god")
soulAdd:register()

-- /soulfiretest <dano>: GM testa dano de FOGO recebido (prova da absorcao)
local soulFire = TalkAction("/soulfiretest")

function soulFire.onSay(player, words, param)
	logCommand(player, words, param)
	local amount = tonumber(param) or 10000
	local before = player:getHealth()
	local combat = Combat()
	combat:setParameter(COMBAT_PARAM_TYPE, COMBAT_FIRE)
	combat:setParameter(COMBAT_PARAM_EFFECT, CONST_ME_FIREAREA)
	combat:execute(player, Variant(player:getPosition()))
	local after = player:getHealth()
	logger.info("[soul-god] firetest dano={} HP antes={} depois={} perda={}", amount, before, after, before - after)
	player:sendTextMessage(MESSAGE_EVENT_ADVANCE, string.format("firetest %d -> perdeu %d HP", amount, before - after))
	return true
end

soulFire:separator(" ")
soulFire:groupType("god")
soulFire:register()

-- /souluneq: GM tira o item do slot (para comparar com/sem)
local soulUnequip = TalkAction("/souluneq")

function soulUnequip.onSay(player, words, param)
	logCommand(player, words, param)
	local targetPlayer = player
	if param and param ~= "" then
		local other = Player(param:trim())
		if other then targetPlayer = other end
	end
	local item = targetPlayer:getSlotItem(CONST_SLOT_RING)
	if item and item:getId() == SOUL_ITEM_ID then
		item:remove()
		logger.info("[soul-god] unequip ok em {}", targetPlayer:getName())
	end
	return true
end

soulUnequip:separator(" ")
soulUnequip:groupType("god")
soulUnequip:register()
