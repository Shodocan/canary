-- Customizacao task-9 (servidor solo): !autoloot (substitui o talkaction nativo)
-- Sem parametro = alterna ON(all)/OFF. Tambem aceita: !autoloot all | on | off
-- Usa o sistema nativo de autoloot (Features.AutoLoot = 2/1/0) E grava o KV
-- custom.autoloot usado pelo callback postdroploot_autoloot.lua (fallback -> Loot Bag).
local feature = TalkAction("!autoloot")

local validValues = { "all", "on", "off" }

local function setAutoloot(player, value)
	player:setFeature(Features.AutoLoot, value)
	player:kv():set("custom.autoloot", value ~= 0)
	if value == 2 then
		player:sendTextMessage(MESSAGE_EVENT_ADVANCE, "Autoloot: ON (todos os kills, inclusive bosses).")
		player:sendTextMessage(MESSAGE_EVENT_ADVANCE, "Respeita o Loot Filter do cliente. Defina a Loot Bag como 'loot container' (clique direito nela) para o loot ir pra ela.")
	elseif value == 1 then
		player:sendTextMessage(MESSAGE_EVENT_ADVANCE, "Autoloot: ON (kills normais; bosses nao).")
	else
		player:sendTextMessage(MESSAGE_EVENT_ADVANCE, "Autoloot: OFF")
	end
end

function feature.onSay(player, words, param)
	if not configManager.getBoolean(configKeys.AUTOLOOT) then
		player:sendTextMessage(MESSAGE_EVENT_ADVANCE, "Autoloot desabilitado no servidor (autoLoot=false).")
		return true
	end

	local p = (param or ""):trim():lower()
	if p == "" then
		local current = player:getFeature(Features.AutoLoot) or 0
		setAutoloot(player, current == 0 and 2 or 0)
		return true
	end
	if not table.contains(validValues, p) then
		player:sendTextMessage(MESSAGE_EVENT_ADVANCE, "Uso: !autoloot [all/on/off] (sem parametro alterna ON/OFF)")
		return true
	end
	if p == "all" then
		setAutoloot(player, 2)
	elseif p == "on" then
		setAutoloot(player, 1)
	else
		setAutoloot(player, 0)
	end
	return true
end

feature:separator(" ")
feature:groupType("normal")
feature:register()
