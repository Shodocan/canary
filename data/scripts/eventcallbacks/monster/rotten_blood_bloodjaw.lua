--[[
	Efeito 2 da Bakragore's Taint: criatura morta pode virar um Bloodjaw.

	OFICIAL (https://tibia.gg/en/wiki/rotten-blood): "Dying creatures can respawn
	as Bloodjaws (more HP/damage, XP, no loot)". E' o 2o taint, ou seja, precisa
	de total >= 2 (https://tibia.gg lista o efeito na 2a maldicao). Com a 5a
	maldicao a frequencia aumenta ("Bloodjaws will spawn from dead creatures
	more often").

	Gancho: o EventCallback `monsterOnDropLoot` (mesmo caminho ja' provado pelo
	drop do tainted/darklight heart, src/creatures/monsters/monster.cpp:3432 --
	roda em toda morte de monstro com corpse e loot ativo). O owner do corpse e'
	quem tem a maldicao.

	Config em lib/quests/rotten_blood_taints.lua (chance, nome, fontes).
]]
local callback = EventCallback("RottenBloodBloodjawSpawn")

function callback.monsterOnDropLoot(monster, corpse)
	if not monster or not corpse then
		return
	end

	local mType = monster:getType()
	if not mType then
		return
	end

	if RottenBloodTaints.BLOODJAW_EXCLUDE[mType:getName()] then
		return
	end

	local position = monster:getPosition()
	if not RottenBloodTaints.areaAt(position) then
		return
	end

	local player = Player(corpse:getCorpseOwner())
	if not player then
		return
	end

	local total = RottenBloodTaints.total(player)
	if total < 2 then
		return
	end

	local chance = (total >= RottenBloodTaints.MAX) and RottenBloodTaints.BLOODJAW_CHANCE_MAX
		or RottenBloodTaints.BLOODJAW_CHANCE
	if math.random(1, 100) > chance then
		return
	end

	local spawned = Game.createMonster(RottenBloodTaints.BLOODJAW_NAME, position, true, true)
	if spawned then
		RottenBloodTaints.bloodjawCount = (RottenBloodTaints.bloodjawCount or 0) + 1
		logger.info("[rotten-taint] Bloodjaw nasceu em {} {} {} (taints={}, chance={}%, spawn #{})",
			position.x, position.y, position.z, total, chance, RottenBloodTaints.bloodjawCount)
	else
		logger.warn("[rotten-taint] Bloodjaw NAO nasceu em {} {} {}",
			position.x, position.y, position.z)
	end
end

callback:register()
