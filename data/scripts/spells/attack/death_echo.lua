-- Death Echo (sorcerer) -- spell do cliente 15.x ausente do datapack do Canary 3.22.
-- Dados oficiais (tibia.gg): words "exevo mort ora" | level 120 | mana 150 |
-- cooldown 6s / grupo 2s | death, 5x5 na mira | eco de 50% do dano 1 s depois | id 310.
-- Implementacao: 5x5 no alvo; o eco e agendado (addEvent 1 s) na mesma posicao.
-- Formula: aproximada a partir de Hell's Core / Rage of the Skies.
local ECHO_DELAY = 1000

local combat = Combat()
combat:setParameter(COMBAT_PARAM_TYPE, COMBAT_DEATHDAMAGE)
combat:setParameter(COMBAT_PARAM_EFFECT, CONST_ME_MORTAREA)
combat:setArea(createCombatArea(AREA_CIRCLE5X5))

function onGetFormulaValues(player, level, maglevel)
	local min = (level / 5) + (maglevel * 4)
	local max = (level / 5) + (maglevel * 6)
	return -min, -max
end

combat:setCallback(CALLBACK_PARAM_LEVELMAGICVALUE, "onGetFormulaValues")

local echoCombat = Combat()
echoCombat:setParameter(COMBAT_PARAM_TYPE, COMBAT_DEATHDAMAGE)
echoCombat:setParameter(COMBAT_PARAM_EFFECT, CONST_ME_MORTAREA)
echoCombat:setArea(createCombatArea(AREA_CIRCLE5X5))

function onGetEchoFormulaValues(player, level, maglevel)
	local min = ((level / 5) + (maglevel * 4)) / 2
	local max = ((level / 5) + (maglevel * 6)) / 2
	return -min, -max
end

echoCombat:setCallback(CALLBACK_PARAM_LEVELMAGICVALUE, "onGetEchoFormulaValues")

local function executeEcho(playerId, x, y, z)
	local player = Player(playerId)
	if not player then
		return
	end
	local var = { type = 2, pos = Position(x, y, z) } -- VARIANT_POSITION
	echoCombat:execute(player, var)
end

local spell = Spell("instant")

function spell.onCastSpell(creature, var)
	if not combat:execute(creature, var) then
		return false
	end
	local target = creature:getTarget()
	local position = target and target:getPosition() or creature:getPosition()
	addEvent(executeEcho, ECHO_DELAY, creature:getId(), position.x, position.y, position.z)
	return true
end

spell:group("attack")
spell:id(310)
spell:name("Death Echo")
spell:words("exevo mort ora")
spell:castSound(SOUND_EFFECT_TYPE_SPELL_OR_RUNE)
spell:level(120)
spell:mana(150)
spell:isPremium(true)
spell:range(7)
spell:needTarget(true)
spell:blockWalls(true)
spell:cooldown(6 * 1000)
spell:groupCooldown(2 * 1000)

spell:vocation("sorcerer;true", "master sorcerer;true")
spell:register()
