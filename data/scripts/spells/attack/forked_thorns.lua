-- Forked Thorns (druid) -- spell do cliente 15.x ausente do datapack do Canary 3.22.
-- Dados oficiais (tibia.gg): words "exevo fur tera" | level 80 | mana 180 |
-- cooldown 6s / grupo 2s | earth | encadeia alvo + ate 5 inimigos num raio de 4 sqm | id 318.
-- Implementacao: area 5x5 centrada no alvo (encadeamento oficial simplificado p/ area).
-- Formula: aproximada a partir de Terra Wave / Wrath of Nature.
local combat = Combat()
combat:setParameter(COMBAT_PARAM_TYPE, COMBAT_EARTHDAMAGE)
combat:setParameter(COMBAT_PARAM_EFFECT, CONST_ME_SMALLPLANTS)
combat:setArea(createCombatArea(AREA_CIRCLE5X5))

function onGetFormulaValues(player, level, maglevel)
	local min = (level / 5) + (maglevel * 3.5)
	local max = (level / 5) + (maglevel * 5.5)
	return -min, -max
end

combat:setCallback(CALLBACK_PARAM_LEVELMAGICVALUE, "onGetFormulaValues")

local spell = Spell("instant")

function spell.onCastSpell(creature, var)
	return combat:execute(creature, var)
end

spell:group("attack")
spell:id(318)
spell:name("Forked Thorns")
spell:words("exevo fur tera")
spell:castSound(SOUND_EFFECT_TYPE_SPELL_OR_RUNE)
spell:level(80)
spell:mana(180)
spell:isPremium(true)
spell:range(7)
spell:needTarget(true)
spell:blockWalls(true)
spell:cooldown(6 * 1000)
spell:groupCooldown(2 * 1000)

spell:vocation("druid;true", "elder druid;true")
spell:register()
