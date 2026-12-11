local regenerateStamina = CreatureEvent("RegenerateStamina")

function regenerateStamina.onLogin(player)
	if not configManager.getBoolean(configKeys.STAMINA_SYSTEM) then
		return true
	end

	local lastLogout = player:getLastLogout()
	local offlineTime = lastLogout ~= 0 and math.min(os.time() - lastLogout, 86400 * 21) or 0

	offlineTime = offlineTime - 600

	if offlineTime < 180 then
		return true
	end

	local staminaMinutes = player:getStamina()
	local maxNormalStaminaRegen = 2340 - math.min(2340, staminaMinutes)
	-- Customizacao task-9: stamina offline x20 (1 ponto a cada 9s em vez de 3 min)
	local STAMINA_OFFLINE_MULTIPLIER = 20
	local regainStaminaMinutes = (offlineTime / 180) * STAMINA_OFFLINE_MULTIPLIER

	if regainStaminaMinutes > maxNormalStaminaRegen then
		local happyHourStaminaRegen = (offlineTime - (maxNormalStaminaRegen * 180)) / 360
		staminaMinutes = math.min(2520, math.max(2340, staminaMinutes) + happyHourStaminaRegen)
	else
		staminaMinutes = staminaMinutes + regainStaminaMinutes
	end

	player:setStamina(staminaMinutes)
	return true
end

regenerateStamina:register()
