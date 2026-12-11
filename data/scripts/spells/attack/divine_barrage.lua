-- Divine Barrage (paladino) -- spell do cliente 15.x que o datapack do Canary 3.22 nao tem.
-- Implementada para o auto-learn (custom_solo_helpers.lua) poder ensina-la.
-- Dados oficiais (tibia.gg/wiki): words "exori dir san" | level 70 | mana 175 |
-- cooldown 4s / grupo 2s | dano holy, escala com magic level | spell id do cliente 302.
-- Efeito: acerta o alvo e a area ao redor (3x3 centrado no alvo).
-- Formula: aproximada a partir de Divine Caldera (mesma familia), ajustada p/ level 70.
local combat = Combat()
combat:setParameter(COMBAT_PARAM_TYPE, COMBAT_HOLYDAMAGE)
combat:setParameter(COMBAT_PARAM_EFFECT, CONST_ME_HOLYAREA)
combat:setArea(createCombatArea(AREA_CIRCLE3X3))

function onGetFormulaValues(player, level, maglevel)
	local min = (level / 5) + (maglevel * 4.5)
	local max = (level / 5) + (maglevel * 6.5)
	return -min, -max
end

combat:setCallback(CALLBACK_PARAM_LEVELMAGICVALUE, "onGetFormulaValues")

local spell = Spell("instant")

function spell.onCastSpell(creature, var)
	return combat:execute(creature, var)
end

spell:group("attack")
spell:id(302)
spell:name("Divine Barrage")
spell:words("exori dir san")
spell:castSound(SOUND_EFFECT_TYPE_SPELL_OR_RUNE)
spell:level(70)
spell:mana(175)
spell:isPremium(true)
spell:range(7)
spell:needTarget(true)
spell:blockWalls(true)
spell:cooldown(4 * 1000)
spell:groupCooldown(2 * 1000)

spell:vocation("paladin;true", "royal paladin;true")
spell:register()
