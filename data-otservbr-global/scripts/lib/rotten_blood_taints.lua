--[[
	Bakragore's Taint (Rotten Blood Quest) -- estado e efeitos compartilhados.

	FONTE OFICIAL (conferida em 11/12/2026):
	  https://tibia.gg/en/wiki/rotten-blood
	    "Each of the four boss kills applies one permanent Bakragore's Taint to
	     every player, always in the same order regardless of which boss you
	     kill:" 1o troca de posicao, 2o Bloodjaw, 3o root + 4o elemento,
	     4o +14% de dano recebido, 5o (Bakragore) amplifica os quatro.
	    "A Bloodshade can clear your taints ({manage}) once every 68 hours."
	  https://www.tibiaqa.com/33839 (TibiaQA, resposta selecionada):
	    "After 68 hours of getting a taint, players are able to reset them by
	     talking to A Bloodshade." / "Defeating Bakragore ... unlocks ... To
	     fight Bakragore again, clear all four progenies again."

	MODELO (2 chaves, nao 1):
	  taints      = maldicoes NORMAIS, 0..4, uma por boss derrotado (janela de
	                20 h do boss). Sao elas que abrem a entrada do Bakragore.
	  finalTaint  = 5a maldicao ("final"), 0/1, concedida ao derrotar o
	                Bakragore e PERSISTENTE (nao some ao morrer nem ao trocar de
	                area). Ao derrotar o Bakragore as NORMAIS sao zeradas
	                (oficial: "will have their regular taints reset").
	  total       = taints + finalTaint  (max 5, e' o que a UI mostra em N/5).

	Ou seja: 1 (final sozinha) -> 5 (final + as quatro normais). O contador
	nunca "trava em 4": a 4a normal da 4/5 e o Bakragore fecha em 5/5.

	Os GANHOS de taint e as mensagens ficam em
	scripts/quests/rotten_blood_quest/creaturescripts_bosses_killed.lua.

	AREAS: retangulos tirados do proprio mapa do servidor
	(flood-fill 3D do otservbr.otbm a partir das posicoes das 4 entradas). Os
	quatro retangulos sao disjuntos, o que permite dizer QUAL area e' -- e' o
	que da o 4o elemento certo (Death/Fire/Energy/Earth).
]]

if RottenBloodTaints then
	return
end

RottenBloodTaints = {}

-- 4 maldicoes normais + a final = 5 (oficial).
RottenBloodTaints.MAX = 5
RottenBloodTaints.MAX_REGULAR = 4

-- Janela oficial de limpeza pelo NPC A Bloodshade.
RottenBloodTaints.RESET_SECONDS = 68 * 60 * 60

-- Efeito #4: +14% de dano recebido, com >= 4 taints (total).
RottenBloodTaints.DAMAGE_BONUS = 0.14

-- Efeito #3: root + 4o elemento, com >= 3 taints (total).
RottenBloodTaints.ROOT_CHANCE = 15 -- %
RottenBloodTaints.ELEMENT_CHANCE = 20 -- %
RottenBloodTaints.ELEMENT_RATIO = 0.40 -- dano extra, fracao do golpe

-- Efeito #1: criatura melee troca de posicao com o jogador, com aviso de 2 s.
RottenBloodTaints.SWAP_CHANCE = 12 -- % por golpe recebido
RottenBloodTaints.SWAP_WARN_MS = 2000 -- aviso no SQM antes da troca (oficial)
RottenBloodTaints.SWAP_RANGE = 6 -- tiles

-- Efeito #2: Bloodjaw no lugar da criatura morta, com >= 2 taints (total).
RottenBloodTaints.BLOODJAW_CHANCE = 10 -- %
RottenBloodTaints.BLOODJAW_CHANCE_MAX = 25 -- % (com a 5a maldicao)
RottenBloodTaints.BLOODJAW_NAME = "Bloodjaw"

RottenBloodTaints.DEBUG = true

--[[
	Areas de caca do Rotten Blood. `element` = 4o elemento oficial da area;
	nil = area sem 4o elemento (Blood Vestibule / sala do Bakragore, onde o
	+14% ainda vale mas nao ha elemento de area).
]]
RottenBloodTaints.AREAS = {
	{ name = "Jaded Roots", element = COMBAT_DEATHDAMAGE, x1 = 33792, x2 = 33951, y1 = 31645, y2 = 31774, z1 = 11, z2 = 15 },
	{ name = "Gloom Pillars", element = COMBAT_ENERGYDAMAGE, x1 = 33799, x2 = 33938, y1 = 31807, y2 = 31936, z1 = 12, z2 = 15 },
	{ name = "Putrefactory", element = COMBAT_EARTHDAMAGE, x1 = 33993, x2 = 34128, y1 = 31655, y2 = 31771, z1 = 12, z2 = 15 },
	{ name = "Darklight Core", element = COMBAT_FIREDAMAGE, x1 = 33982, x2 = 34138, y1 = 31805, y2 = 31933, z1 = 12, z2 = 15 },
	{ name = "Blood Vestibule", element = nil, x1 = 34050, x2 = 34139, y1 = 31968, y2 = 32066, z1 = 12, z2 = 15 },

	-- Salas dos bosses (specPos de actions_<boss>_lever.lua): as maldicoes
	-- valem na luta dos filhos e do Bakragore. Vem ANTES do hub, que as
	-- contem, para o 4o elemento sair certo.
	{ name = "Murcion (Jaded Roots)", element = COMBAT_DEATHDAMAGE, x1 = 32999, x2 = 33019, y1 = 32359, y2 = 32376, z1 = 15, z2 = 15 },
	{ name = "Vemiath (Darklight Core)", element = COMBAT_FIREDAMAGE, x1 = 33035, x2 = 33053, y1 = 32327, y2 = 32345, z1 = 15, z2 = 15 },
	{ name = "Chagorz (Gloom Pillars)", element = COMBAT_ENERGYDAMAGE, x1 = 33034, x2 = 33052, y1 = 32357, y2 = 32376, z1 = 15, z2 = 15 },
	{ name = "Ichgahal (Putrefactory)", element = COMBAT_EARTHDAMAGE, x1 = 32998, x2 = 33018, y1 = 32326, y2 = 32343, z1 = 15, z2 = 15 },
	{ name = "Bakragore (luta)", element = nil, x1 = 33034, x2 = 33053, y1 = 32389, y2 = 32410, z1 = 15, z2 = 15 },

	-- Hub dos levers (onde os jogadores esperam). Por ultimo: contem as salas.
	{ name = "Hub dos levers", element = nil, x1 = 32971, x2 = 33079, y1 = 32336, y2 = 32405, z1 = 15, z2 = 15 },
}

--[[ Monstros que NAO podem virar Bloodjaw: o proprio Bloodjaw (evita cadeia),
     o Elder Bloodjaw (86k HP, summon do Bakragore) e os bosses/echoes.
     Qualquer OUTRA criatura morta dentro da area pode virar Bloodjaw
     ("Dying creatures can respawn as Bloodjaws"). ]]
RottenBloodTaints.BLOODJAW_EXCLUDE = {
	["Bloodjaw"] = true,
	["Elder Bloodjaw"] = true,
	["Murcion"] = true,
	["Vemiath"] = true,
	["Chagorz"] = true,
	["Ichgahal"] = true,
	["Bakragore"] = true,
	["Echo Of Murcion"] = true,
	["Echo Of Vemiath"] = true,
	["Echo Of Chagorz"] = true,
	["Echo Of Ichgahal"] = true,
}

function RottenBloodTaints.kv(player)
	return player:kv():scoped("rotten-blood-quest")
end

function RottenBloodTaints.areaAt(position)
	if not position then
		return nil
	end
	for _, area in ipairs(RottenBloodTaints.AREAS) do
		if position.x >= area.x1 and position.x <= area.x2
			and position.y >= area.y1 and position.y <= area.y2
			and position.z >= area.z1 and position.z <= area.z2 then
			return area
		end
	end
	return nil
end

function RottenBloodTaints.isInArea(position)
	return RottenBloodTaints.areaAt(position) ~= nil
end

--[[ Estado atual. Devolve regular, final, total e o cache (para reuso). ]]
function RottenBloodTaints.state(player)
	local kv = RottenBloodTaints.kv(player)
	local regular = math.floor(tonumber(kv:get("taints")) or 0)
	local final = math.floor(tonumber(kv:get("finalTaint")) or 0)
	if regular > RottenBloodTaints.MAX_REGULAR then
		regular = RottenBloodTaints.MAX_REGULAR
	end
	if final > 1 then
		final = 1
	end
	local total = regular + final
	if total > RottenBloodTaints.MAX then
		total = RottenBloodTaints.MAX
	end
	return regular, final, total, kv
end

function RottenBloodTaints.total(player)
	local _, _, total = RottenBloodTaints.state(player)
	return total
end

--[[ Marca o inicio da janela de 68 h (na 1a maldicao do ciclo). ]]
function RottenBloodTaints.markFirstTaint(kv)
	local first = tonumber(kv:get("firstTaint"))
	if not first or first <= 0 then
		kv:set("firstTaint", os.time())
	end
end

--[[ true = o NPC A Bloodshade pode limpar; devolve tambem quanto falta. ]]
function RottenBloodTaints.canReset(player)
	local regular, final, total, kv = RottenBloodTaints.state(player)
	if total <= 0 then
		return false, 0, regular, final
	end
	local first = tonumber(kv:get("firstTaint"))
	if not first or first <= 0 then
		-- linha antiga (antes da janela existir): libera na hora
		return true, 0, regular, final
	end
	local elapsed = os.time() - first
	if elapsed >= RottenBloodTaints.RESET_SECONDS then
		return true, 0, regular, final
	end
	return false, RottenBloodTaints.RESET_SECONDS - elapsed, regular, final
end

--[[ Limpa as normais (e a final so' quando pedido). ]]
function RottenBloodTaints.reset(player, includeFinal)
	local kv = RottenBloodTaints.kv(player)
	local regular, final = RottenBloodTaints.state(player)
	kv:set("taints", 0)
	kv:set("firstTaint", 0)
	if includeFinal then
		kv:set("finalTaint", 0)
	end
	return regular, final
end

function RottenBloodTaints.formatClock(seconds)
	seconds = math.max(0, math.floor(seconds))
	return string.format("%dh %02dm", math.floor(seconds / 3600), math.floor((seconds % 3600) / 60))
end

--[[
	Efeito 1 (1a maldicao): criatura melee troca de posicao com o jogador.
	OFICIAL: "Monsters that attack melee have a chance to switch positions with
	a player within a certain radius of distance. It will be indicated 2 seconds
	before it happens through an effect on the SQM where the target player is
	currently."

	Chamado pelo Creature:onDrainHealth (data/events/scripts/creature.lua) quando
	uma criatura acerta o jogador dentro da area. Aviso = efeito nos DOIS SQM,
	a troca em si roda 2 s depois (addEvent) e so' acontece se os dois ainda
	estiverem nos tiles originais.
]]
function RottenBloodTaints.trySwap(player, monster, area)
	if math.random(1, 100) > RottenBloodTaints.SWAP_CHANCE then
		return false
	end

	local playerPosition = player:getPosition()
	local monsterPosition = monster:getPosition()
	if playerPosition.z ~= monsterPosition.z then
		return false
	end
	local distance = math.abs(playerPosition.x - monsterPosition.x) + math.abs(playerPosition.y - monsterPosition.y)
	if distance > RottenBloodTaints.SWAP_RANGE then
		return false
	end

	playerPosition:sendMagicEffect(CONST_ME_MAGIC_BLUE)
	monsterPosition:sendMagicEffect(CONST_ME_MAGIC_BLUE)

	addEvent(function()
		local currentPlayerPosition = player:getPosition()
		local currentMonsterPosition = monster:getPosition()
		if currentPlayerPosition.x ~= playerPosition.x or currentPlayerPosition.y ~= playerPosition.y
			or currentPlayerPosition.z ~= playerPosition.z then
			return
		end
		if currentMonsterPosition.x ~= monsterPosition.x or currentMonsterPosition.y ~= monsterPosition.y
			or currentMonsterPosition.z ~= monsterPosition.z then
			return
		end

		player:teleportTo(monsterPosition, false)
		monster:teleportTo(playerPosition, false)
		if RottenBloodTaints.DEBUG then
			logger.info("[rotten-taint] troca de posicao em {}: jogador {},{} <-> criatura {},{}",
				area.name, playerPosition.x, playerPosition.y, monsterPosition.x, monsterPosition.y)
		end
	end, RottenBloodTaints.SWAP_WARN_MS)

	return true
end
