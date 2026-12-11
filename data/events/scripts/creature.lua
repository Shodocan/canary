function Creature:onTargetCombat(target)
	if not self then
		return true
	end

	if (target:isMonster() and self:isPlayer() and target:getMaster() == self) or (self:isMonster() and target:isPlayer() and self:getMaster() == target) then
		return RETURNVALUE_YOUMAYNOTATTACKTHISCREATURE
	end

	if not IsRetroPVP() or PARTY_PROTECTION ~= 0 then
		if self:isPlayer() and target:isPlayer() then
			local party = self:getParty()
			if party then
				local targetParty = target:getParty()
				if targetParty and targetParty == party then
					return RETURNVALUE_YOUMAYNOTATTACKTHISPLAYER
				end
			end
		end
	end

	if not IsExpertPVP() and (not IsRetroPVP() or ADVANCED_SECURE_MODE ~= 0) then
		if self:isPlayer() and target:isPlayer() then
			if self:hasSecureMode() then
				return RETURNVALUE_YOUMAYNOTATTACKTHISPLAYER
			end
		end
	end

	self:addEventStamina(target)
	return true
end

function Creature:onChangeOutfit(outfit)
	if self:isPlayer() then
		local familiarLookType = self:getFamiliarLooktype()
		if familiarLookType ~= 0 then
			for _, summon in pairs(self:getSummons()) do
				if summon:getType():familiar() then
					if summon:getOutfit().lookType ~= familiarLookType then
						summon:setOutfit({ lookType = familiarLookType })
					end
					break
				end
			end
		end
	end
	return true
end

--[[
	Bakragore's Taint (Rotten Blood) -- efeitos 1, 3 e 4 no alvo do dano.

	OFICIAL (https://tibia.gg/en/wiki/rotten-blood, 11/12/2026):
	  1a maldicao: criatura melee pode trocar de posicao com o jogador, com aviso
	               2 s antes (efeito no SQM) -> total >= 1
	  3a maldicao: "Creatures can root you and add a 4th damage element
	               (Jaded Roots: Death, Darklight Core: Fire, Gloom Pillars:
	               Energy, Putrefactory: Earth)"  -> precisa de total >= 3
	  4a maldicao: "You take 14% increased damage from all sources" -> total >= 4

	Este e' o unico ponto que consegue ALTERAR o dano que chega no jogador:
	`game.cpp` chama `eventCreatureOnDrainHealth(target, attacker, ...)` para
	todo mundo (players inclusive) e usa os valores de VOLTA. O EventCallback
	`creatureOnDrainHealth` e' `(void)` e nao serve para isso.
	O +14% e' aplicado sobre qualquer fonte; root/4o elemento so' quando o
	atacante e' criatura. Tudo so' dentro das areas do Rotten Blood.

	Aproximacao assumida (documentada em docs/reference/rotten-blood-taint.md):
	o 4o elemento nao e' um ataque separado da criatura -- ele entra como dano
	SECUNDARIO do mesmo golpe, com o tipo elemental da area.
]]
local TAINT_ROOT_TICKS = 3000

function Creature:onDrainHealth(attacker, typePrimary, damagePrimary, typeSecondary, damageSecondary, colorPrimary, colorSecondary)
	if not self then
		return typePrimary, damagePrimary, typeSecondary, damageSecondary, colorPrimary, colorSecondary
	end

	if not attacker then
		return typePrimary, damagePrimary, typeSecondary, damageSecondary, colorPrimary, colorSecondary
	end

	if not RottenBloodTaints or not self:isPlayer() or damagePrimary <= 0
		or typePrimary == COMBAT_HEALING then
		return typePrimary, damagePrimary, typeSecondary, damageSecondary, colorPrimary, colorSecondary
	end

	local total = RottenBloodTaints.total(self)
	if total < 1 then
		return typePrimary, damagePrimary, typeSecondary, damageSecondary, colorPrimary, colorSecondary
	end

	local area = RottenBloodTaints.areaAt(self:getPosition())
	if not area then
		return typePrimary, damagePrimary, typeSecondary, damageSecondary, colorPrimary, colorSecondary
	end

	local raw = damagePrimary

	-- efeito 1: troca de posicao com aviso de 2 s (precisa de 1 taint)
	if attacker:isMonster() then
		RottenBloodTaints.trySwap(self, attacker, area)
	end

	if total < 3 then
		return typePrimary, damagePrimary, typeSecondary, damageSecondary, colorPrimary, colorSecondary
	end

	-- efeito 4: +14% de dano recebido de QUALQUER fonte
	if total >= 4 then
		damagePrimary = math.ceil(raw * (1 + RottenBloodTaints.DAMAGE_BONUS))
		if RottenBloodTaints.DEBUG then
			logger.info("[rotten-taint] +14% dano em {} em {}: bruto={} final={} (taints={})",
				self:getName(), area.name, raw, damagePrimary, total)
		end
	end

	-- efeito 3: root + 4o elemento, so' quando quem bate e' criatura
	if attacker:isMonster() then
		if math.random(1, 100) <= RottenBloodTaints.ROOT_CHANCE then
			local condition = Condition(CONDITION_ROOTED)
			condition:setParameter(CONDITION_PARAM_TICKS, TAINT_ROOT_TICKS)
			self:addCondition(condition)
			if RottenBloodTaints.DEBUG then
				logger.info("[rotten-taint] root em {} ({})", self:getName(), area.name)
			end
		end

		if area.element and math.random(1, 100) <= RottenBloodTaints.ELEMENT_CHANCE then
			local extra = math.ceil(raw * RottenBloodTaints.ELEMENT_RATIO)
			if damageSecondary > 0 then
				damageSecondary = damageSecondary + extra
			else
				typeSecondary = area.element
				damageSecondary = extra
			end
			if RottenBloodTaints.DEBUG then
				logger.info("[rotten-taint] 4o elemento {} em {} (+{} dano)", area.name,
					self:getName(), extra)
			end
		end
	end

	return typePrimary, damagePrimary, typeSecondary, damageSecondary, colorPrimary, colorSecondary
end
