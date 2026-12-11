-- Thousand Fist Blows (monk) -- spell do cliente 15.x ausente do datapack do Canary 3.22.
-- Dados oficiais (tibia.gg): words "exori mas amp pug" | level 120 | mana 145 |
-- cooldown 8s / grupo 2s | fisico | acerta o alvo e a area ao redor | id 301.
-- Formula: mesmo padrao das spells de monk do datapack (base power 62).
local SPELL_BASE_POWER = 62

local combat = Combat()
combat:setParameter(COMBAT_PARAM_TYPE, COMBAT_PHYSICALDAMAGE)
combat:setParameter(COMBAT_PARAM_EFFECT, CONST_ME_WHIRLWIND_BLOW_WHITE)
combat:setParameter(COMBAT_PARAM_BLOCKARMOR, 1)
combat:setParameter(COMBAT_PARAM_USECHARGES, 1)
combat:setArea(createCombatArea(AREA_CIRCLE3X3))

function onGetFormulaValues(player, skill, attack, factor)
	local damageHealing = player:calculateFlatDamageHealing()
	local damage = SPELL_BASE_POWER * (skill / 100) * (attack / 10) + damageHealing
	local min = damage - (damage / 10)
	local max = damage + (damage / 10)
	return -min, -max
end

combat:setCallback(CALLBACK_PARAM_SKILLVALUE, "onGetFormulaValues")

local spell = Spell("instant")

function spell.onCastSpell(creature, var)
	return combat:execute(creature, var)
end

spell:group("attack")
spell:id(301)
spell:name("Thousand Fist Blows")
spell:words("exori mas amp pug")
spell:castSound(SOUND_EFFECT_TYPE_SPELL_OR_RUNE)
spell:level(120)
spell:mana(145)
spell:isPremium(true)
spell:range(7)
spell:needTarget(true)
spell:blockWalls(true)
spell:cooldown(8 * 1000)
spell:groupCooldown(2 * 1000)

spell:vocation("monk;true", "exalted monk;true")
spell:register()
