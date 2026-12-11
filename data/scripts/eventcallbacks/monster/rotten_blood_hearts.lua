--[[
	CUSTOM 08/12/2026: "tainted heart" (43855) e "darklight heart" (43854) nao
	existiam no items.xml — o npc/altar.lua pedia 5 de cada e nada dropava.

	Mecanica OFICIAL (tibiadb.wiki/item/tainted-heart, /darklight-heart):
	  "Can be dropped by anyone contributing to the kill of the monsters in the
	   Rotten Blood Quest areas, but only if they have at least one Bakragore's
	   Taint. It will be dropped through the Reward Container system."

	Ou seja: nao e loot de corpo, nao vem de boss — e dos MONSTROS DAS AREAS e
	so com taint >= 1.  A entrega vai para o REWARD CONTAINER, agrupada no
	container do DIA (um por dia, como o reward de boss), via
	addItemBatchToPaginedContainer (a mesma API do /addreward).

	FIX 11/12/2026 (bug de persistencia, report "cacou 1h e nao dropou nada"):
	o container do dia era criado com os.time(), que devolve SEGUNDOS, mas todo
	o sistema de reward do servidor usa MILISSEGUNDOS (systemTime()/OTSYS_TIME(),
	getTimeMsNow(), container:registerReward(), /addreward). O
	IOLoginDataSave::saveRewardItems so grava o reward se
	getTimeMsNow() - rewardId <= 7 dias: com o id em segundos (~1,77e9) a
	diferenca dava ~1,76e12 ms (20 dias) e o container NUNCA entrava em
	player_rewards. Resultado pratico: o coracao era entregue no reward
	container em memoria (e o log [rotten-hearts] saia), mas sumia no primeiro
	relog/restart.  Agora o id do container do dia e em ms, igual ao resto do
	servidor.

	Observacao: o coracao NAO vai para o corpo. Para o NPC Altar contar
	(getItemCount) o jogador precisa abrir a Reward Chest e coletar.

	Ajuste fino: HEART_CHANCE (escala 1..100000; 100000 = 100%).
]]
local TAINTED_HEART = 43855
local DARKLIGHT_HEART = 43854
local HEART_CHANCE = 1500 -- 1,5% por coracao por kill (o oficial e raro)

-- monstros das areas do Rotten Blood (os 22 de monster/quests/rotten_blood)
local AREA_MONSTERS = {
	["Bloated Man-Maggot"] = true, ["Converter"] = true,
	["Darklight Construct"] = true, ["Darklight Emitter"] = true,
	["Darklight Matter"] = true, ["Darklight Source"] = true,
	["Darklight Striker"] = true, ["Echo Of Chagorz"] = true,
	["Echo Of Ichgahal"] = true, ["Echo Of Murcion"] = true,
	["Echo Of Vemiath"] = true, ["Elder Bloodjaw"] = true,
	["Meandering Mushroom"] = true, ["Mushroom"] = true,
	["Mycobiontic Beetle"] = true, ["Oozing Carcass"] = true,
	["Oozing Corpus"] = true, ["Rotten Man-Maggot"] = true,
	["Sopping Carcass"] = true, ["Sopping Corpus"] = true,
	["Walking Pillar"] = true, ["Wandering Pillar"] = true,
}

-- o rewardId do servidor e um timestamp em MILISSEGUNDOS (ver systemTime()).
local MS_PER_DAY = 24 * 60 * 60 * 1000

-- container do DIA: todos os drops do dia caem no mesmo reward (o cliente
-- agrupa por timestamp; usar o inicio do dia evita um container por drop).
local function rewardDoDia(player)
	local agora = systemTime() -- ms desde a epoch (NAO usar os.time(), que e em segundos)
	local inicio = agora - (agora % MS_PER_DAY)
	local bag = player:getReward(inicio, true)
	if bag then
		return bag
	end
	return player:getReward(systemTime(), true)   -- fallback
end

local callback = EventCallback("RottenBloodHeartsDrop")

function callback.monsterOnDropLoot(monster, corpse)
	if not monster or not corpse then
		return
	end
	local mType = monster:getType()
	if not mType or not AREA_MONSTERS[mType:getName()] then
		return
	end

	local player = Player(corpse:getCorpseOwner())
	if not player then
		return
	end

	-- condicao oficial: pelo menos 1 taint
	local taints = player:kv():scoped("rotten-blood-quest"):get("taints") or 0
	if taints < 1 then
		return
	end

	local bag = nil
	local function entrega(itemId)
		if math.random(1, 100000) > HEART_CHANCE then
			return
		end
		if not bag then
			bag = rewardDoDia(player)
		end
		if not bag then
			logger.warn("[rotten-hearts] sem reward container para {}", player:getName())
			return
		end
		local added = player:addItemBatchToPaginedContainer(bag, itemId, 1)
		if added and added > 0 then
			local nome = ItemType(itemId):getName()
			player:sendTextMessage(MESSAGE_LOOT,
				nome .. " caiu no seu Reward Container (abra a janela de Reward).")
			logger.info("[rotten-hearts] {} dropou {} para {}", mType:getName(),
				nome, player:getName())
		end
	end

	entrega(TAINTED_HEART)
	entrega(DARKLIGHT_HEART)
end

callback:register()
