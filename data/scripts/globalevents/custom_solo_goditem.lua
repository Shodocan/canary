-- Customizacao (servidor solo): aura do item god "Soul of the Solo" (id 52732)
--
-- 08/12/2026 (pedido do usuario): o items.xml do anel JA da criticalhitchance,
-- criticalhitdamage, lifeleech e manaleech — e a aura aplicava os MESMOS valores
-- de novo, SOMANDO (o usuario mediu: life leech 50% -> 110%, mana 16% -> 56%).
-- Agora a aura NAO repete o que o item ja da:
--   * life leech / mana leech (chance e amount) -> so do items.xml
--   * chance de critico -> so do items.xml (+20%)
--   * dano critico -> so do items.xml (ver 11/12/2026 abaixo)
--   * HP/MP maximo (+1000) -> REMOVIDO (pedido do usuario)
-- Continua na aura: o buff de dano, imunidade a FEAR/ROOT e a regeneracao.
-- Absorcoes de 50% em 10 elementos vem do items.xml.
--
-- 11/12/2026 (pedido do usuario, 3 ajustes):
--   1) critico TOTAL = apenas +50% (antes o total era +250%: 200% da aura + 50%
--      do items.xml). CRIT_DAMAGE = 0 -> a aura nao soma mais nada e sobra o
--      `criticalhitdamage 5000` do items.xml = +50%.
--   2) dano vs monstro NORMAL = +10% (era +50%).
--   3) dano vs BOSS = MANTIDO o fator 2,5x sobre o normal -> 1,10 x 2,5 = 2,75x.
--
-- SEMANTICA MEDIDA no fonte do Canary (24/25) desta VM, nao presumida:
--   * CONDITION_PARAM_SKILL_CRITICAL_HIT_DAMAGE e' SOMA, nao sobrescreve:
--     condition.cpp:1142 grava `skills[SKILL_CRITICAL_HIT_DAMAGE] = value`;
--     ConditionAttributes::updateSkills (condition.cpp:908) chama
--     player->setVarSkill(skill, value); player.cpp:352 faz `varSkills[skill] += modifier`;
--     getSkillLevel (player.cpp:7480) soma varSkills; combat.cpp:2658 usa
--     getSkillLevel(SKILL_CRITICAL_HIT_DAMAGE) no calculo do critico.
--     O items.xml entra no MESMO varSkills pelo EquipItem (movement.cpp:609:
--     `setVarSkill(i, item->getSkill(i))` para `abilities->skills`, que o
--     item_parse.cpp:484 preenche com criticalhitdamage). Logo, com 0 na aura o
--     total fica exatamente os 5000 do items.xml = +50%, tanto se o jogo somar
--     quanto se sobrescrever.
--   * CONDITION_PARAM_BUFF_DAMAGEDEALT usa unidade 100 = 1x:
--     condition.cpp:1227 -> buffsPercent; updatePercentBuffs (condition.cpp:968)
--     calcula `100 * ((valor-100)/100)` e updateBuffs soma em varBuffs (base 100,
--     creature.hpp:909); game.cpp:7927 multiplica `getBuff(BUFF_DAMAGEDEALT)/100.`.
--     Entao 110 = 1,10x e 275 = 2,75x.
local SOUL_ITEM_ID = 52732
local SOUL_SUBID = 9127
local DAMAGE_NORMAL = 1.10      -- +10% vs monstro normal (11/12/2026; era 1.5 = +50%)
local DAMAGE_BOSS_FACTOR = 2.5  -- MANTIDO: fator de boss, composto com o normal
local BUFF_NORMAL = math.floor(DAMAGE_NORMAL * 100)                    -- 110 = 1,10x
local BUFF_BOSS = math.floor(DAMAGE_NORMAL * DAMAGE_BOSS_FACTOR * 100) -- 275 = 2,75x
-- Alternativa descartada (por 1 linha): boss ABSOLUTO 2,5x seria 250
-- (math.floor(DAMAGE_BOSS_FACTOR * 100)). Usado 275 = 1,10 x 2,5 porque o pedido
-- diz "o dano contra boss MANTEM 2,5x" — hoje o codigo entrega o fator 2,5 sobre o
-- normal (era 1,5 x 2,5 = 3,75); manter o fator = 1,10 x 2,5 = 2,75.
local HP_BONUS = 0        -- removido (08/12/2026: o usuario pediu sem +HP)
local MP_BONUS = 0        -- removido (idem)
local REGEN_HP = 250
local REGEN_MANA = 500
local CRIT_CHANCE = 0     -- removido: o items.xml ja da 2000 (somava)
local CRIT_DAMAGE = 0     -- removido (11/12/2026): o items.xml ja da 5000 = +50%
local LEECH_AMOUNT = 0    -- removido: items.xml ja da 3000 (somava)
local LEECH_CHANCE = 0    -- removido: items.xml ja da 100
local MANA_LEECH_AMOUNT = 0 -- removido: items.xml ja da 2000
local MANA_LEECH_CHANCE = 0 -- removido: items.xml ja da 100
local COND_ROOTED = CONDITION_ROOTED or 29
local COND_FEARED = CONDITION_FEARED or 30

local soulState = {}

local function setParamSafe(condition, param, value)
	if param then
		condition:setParameter(param, value)
	end
end

local function isBossTarget(target)
	if not target then
		return false
	end
	local ok, result = pcall(function()
		local mtype = target:getType()
		if not mtype then
			return false
		end
		local okBoss, boss = pcall(function() return mtype:isBoss() end)
		if okBoss and boss then
			return true
		end
		local okReward, rewardBoss = pcall(function() return mtype:isRewardBoss() end)
		if okReward and rewardBoss then
			return true
		end
		return false
	end)
	if ok and result then
		return true
	end
	local okDirect, direct = pcall(function() return target:isBoss() end)
	return (okDirect and direct) or false
end

local function hasSoulEquipped(player)
	local item = player:getSlotItem(CONST_SLOT_RING)
	return item ~= nil and item:getId() == SOUL_ITEM_ID
end

local function clearAura(player)
	player:removeCondition(CONDITION_ATTRIBUTES, CONDITIONID_COMBAT, SOUL_SUBID)
end

-- Aplica uma unica vez (ticks infinitos): nao remove/reaplica a cada segundo,
-- para o maximo nao oscilar e o HP/MP atual poder encher ate o novo maximo.
local function applyAura(player, isBoss)
	local condition = Condition(CONDITION_ATTRIBUTES, CONDITIONID_COMBAT, SOUL_SUBID)
	condition:setParameter(CONDITION_PARAM_TICKS, -1)
	local buff = isBoss and BUFF_BOSS or BUFF_NORMAL
	condition:setParameter(CONDITION_PARAM_BUFF_DAMAGEDEALT, buff)
	setParamSafe(condition, CONDITION_PARAM_SKILL_CRITICAL_HIT_DAMAGE, CRIT_DAMAGE)
	player:addCondition(condition)
	-- 11/12/2026: log de prova (instrumentacao, nao muda efeito) — mostra no boot/log
	-- qual buff foi aplicado e prova que a aura roda sem o +200% de crit.
	logger.info("[custom-solo] aura anel solo: {} buff damagedealt={} (boss={}, crit so do items.xml)",
		player:getName(), buff, tostring(isBoss))
end

local soulAura = GlobalEvent("SoulOfTheSoloAura")

function soulAura.onThink(interval, lastExecution, thinkInterval)
	for _, player in ipairs(Game.getPlayers()) do
		local playerId = player:getId()
		if hasSoulEquipped(player) then
			player:removeCondition(COND_FEARED, CONDITIONID_COMBAT)
			player:removeCondition(COND_ROOTED, CONDITIONID_COMBAT)

			local boss = isBossTarget(player:getTarget())
			local state = soulState[playerId]
			if not state or state.boss ~= boss then
				clearAura(player)
				applyAura(player, boss)
				soulState[playerId] = { boss = boss }
			end

			-- Regen: preenche o atual ate o (novo) maximo.
			if player:getHealth() < player:getMaxHealth() then
				player:addHealth(REGEN_HP)
			end
			if player:getMana() < player:getMaxMana() then
				player:addMana(REGEN_MANA)
			end
		elseif soulState[playerId] then
			soulState[playerId] = nil
			clearAura(player)
		end
	end
	return true
end

soulAura:interval(1000)
soulAura:register()
