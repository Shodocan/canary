-- Ethereal Barrage (paladino) -- spell do cliente 15.x que o datapack do Canary 3.22 nao tem.
-- Implementada para o auto-learn (custom_solo_helpers.lua) poder ensina-la.
-- Dados oficiais (tibia.gg/wiki): words "exori dir moe" | level 60 | mana 135 |
-- cooldown 4s / grupo 2s | dano fisico, escala com distance fighting | spell id 303.
-- Efeito: acerta o alvo e a area ao redor (3x3 centrado no alvo).
-- Formula: aproximada a partir de Ethereal Spear (mesma familia), reduzida por acertar area.
local combat = Combat()
combat:setParameter(COMBAT_PARAM_TYPE, COMBAT_PHYSICALDAMAGE)
combat:setParameter(COMBAT_PARAM_EFFECT, CONST_ME_HITAREA)
combat:setParameter(COMBAT_PARAM_DISTANCEEFFECT, CONST_ANI_ETHEREALSPEAR)
combat:setParameter(COMBAT_PARAM_BLOCKARMOR, 1)
combat:setArea(createCombatArea(AREA_CIRCLE3X3))

function onGetFormulaValues(player, skill, attack, factor)
	local level = player:getLevel()
	local min = (level / 8) + (skill + 25) / 4
	local max = (level / 8) + (skill + 25) / 2
	return -min, -max
end

combat:setCallback(CALLBACK_PARAM_SKILLVALUE, "onGetFormulaValues")

local spell = Spell("instant")

function spell.onCastSpell(creature, var)
	return combat:execute(creature, var)
end

spell:group("attack")
spell:id(303)
spell:name("Ethereal Barrage")
spell:words("exori dir moe")
spell:castSound(SOUND_EFFECT_TYPE_SPELL_OR_RUNE)
spell:level(60)
spell:mana(135)
spell:isPremium(true)
spell:range(7)
spell:needTarget(true)
spell:blockWalls(true)
spell:cooldown(4 * 1000)
spell:groupCooldown(2 * 1000)

spell:vocation("paladin;true", "royal paladin;true")
spell:register()
