-- Shield Slam (knight) -- spell do cliente 15.x ausente do datapack do Canary 3.22.
-- Dados oficiais (tibia.gg): words "exori scu" | level 30 | mana 90 |
-- cooldown 6s / grupo 2s | fisico | acerta inimigos adjacentes, dano pela defesa do escudo | id 316.
-- Implementacao: area ao redor do personagem (3x3); formula usa shielding porque
-- player:getDefense() nao esta exposto ao Lua no Canary. O debuff de -50% no proximo
-- auto-attack do alvo NAO foi implementado (condicao nao existe no datapack).
local combat = Combat()
combat:setParameter(COMBAT_PARAM_TYPE, COMBAT_PHYSICALDAMAGE)
combat:setParameter(COMBAT_PARAM_EFFECT, CONST_ME_GROUNDSHAKER)
combat:setParameter(COMBAT_PARAM_BLOCKARMOR, 1)
combat:setArea(createCombatArea(AREA_CIRCLE3X3))

function onGetFormulaValues(player, skill, attack, factor)
	local level = player:getLevel()
	local defense = player:getSkillLevel(SKILL_SHIELD)
	local min = (level / 5) + (defense * 0.6)
	local max = (level / 5) + (defense * 1.2)
	return -min, -max
end

combat:setCallback(CALLBACK_PARAM_SKILLVALUE, "onGetFormulaValues")

local spell = Spell("instant")

function spell.onCastSpell(creature, var)
	return combat:execute(creature, var)
end

spell:group("attack")
spell:id(316)
spell:name("Shield Slam")
spell:words("exori scu")
spell:castSound(SOUND_EFFECT_TYPE_SPELL_OR_RUNE)
spell:level(30)
spell:mana(90)
spell:isPremium(true)
spell:isSelfTarget(true)
spell:cooldown(6 * 1000)
spell:groupCooldown(2 * 1000)

spell:vocation("knight;true", "elite knight;true")
spell:register()
