-- Customizacao task-9 (servidor solo): familiar SEM cooldown (1s)
-- O cooldown do familiar e calculado em data/libs/functions/player.lua:
--   cooldown = summonDuration * 2 (minutos) -> condicao CONDITION_SPELLCOOLDOWN
-- Aqui redefinimos Player:CreateFamiliarSpell com cooldown de 1 segundo,
-- mantendo a duracao do summon (config familiarTime) e o resto da logica.
function Player:CreateFamiliarSpell(spellId)
	local playerPosition = self:getPosition()
	if not self:isPremium() then
		playerPosition:sendMagicEffect(CONST_ME_POFF)
		self:sendCancelMessage("You need a premium account.")
		return false
	end

	if #self:getSummons() >= 1 and self:getAccountType() < ACCOUNT_TYPE_GOD then
		self:sendCancelMessage("You can't have other summons.")
		playerPosition:sendMagicEffect(CONST_ME_POFF)
		return false
	end

	local familiarName = self:getFamiliarName()
	if not familiarName then
		self:sendCancelMessage(RETURNVALUE_NOTPOSSIBLE)
		playerPosition:sendMagicEffect(CONST_ME_POFF)
		return false
	end

	local summonDuration = 60 * configManager.getNumber(configKeys.FAMILIAR_TIME) / 2
	local condition = Condition(CONDITION_SPELLCOOLDOWN, CONDITIONID_DEFAULT, spellId)

	local createdSuccessfully = self:createFamiliar(familiarName, summonDuration)
	if createdSuccessfully then
		condition:setTicks(1000) -- 1 segundo (era summonDuration * 2 minutos)
		self:addCondition(condition)
		return true
	end

	return false
end
