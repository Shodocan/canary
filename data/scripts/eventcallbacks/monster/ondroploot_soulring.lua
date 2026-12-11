-- batch-2 (2026-12-05): "Soul of the Solo" (item 52732) passa a CAIR no loot
-- de monstros fortes e bosses. O item nao e mais vendido no NPC Teleport Broker
-- (teleport_broker.lua) nem na Game Store (solo_extras.lua).
-- Chance: 2% em bosses (isRewardBoss) e 1% em monstros fortes (exp base >= 2500).
-- Escala de chance: 1..100000 (100000 = 100%).
local ITEM_ID = 52732
local CHANCE_BOSS = 2000 -- 2,00%
local CHANCE_STRONG = 1000 -- 1,00%
local STRONG_EXP = 2500

local callback = EventCallback("MonsterOnDropLootSoulRing")

function callback.monsterOnDropLoot(monster, corpse)
	if not monster or not corpse then
		return
	end

	local mType = monster:getType()
	if not mType then
		return
	end

	local chance = 0
	local isBoss = false
	if mType:isRewardBoss() then
		chance = CHANCE_BOSS
		isBoss = true
	elseif (mType:experience() or 0) >= STRONG_EXP then
		chance = CHANCE_STRONG
	end
	if chance == 0 then
		return
	end

	if math.random(1, 100000) > chance then
		return
	end

	local item = corpse:addItem(ITEM_ID, 1)
	if not item then
		return
	end

	local player = Player(corpse:getCorpseOwner())
	logger.info("[batch2-loot] Soul of the Solo (52732) dropou de {} (boss={}) para {}",
		monster:getName(), tostring(isBoss), player and player:getName() or "?")
	if player then
		player:sendTextMessage(MESSAGE_EVENT_ADVANCE, "Soul of the Solo caiu no loot!")
	end
end

callback:register()
