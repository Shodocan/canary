--[[
	CUSTOM 08/12/2026: "tainted heart" e "darklight heart" nao existiam no
	items.xml — o npc/altar.lua pedia 5 de cada e nada dropava.

	Mecanica OFICIAL (tibiagg.wiki/tainted-heart, /darklight-heart):
	  "Can be dropped by anyone contributing to the kill of the monsters in the
	   Rotten Blood Quest areas, but only if they have at least one Bakragore's
	   Taint. It will be dropped through the Reward Container system."
	  Cada coracao e das areas da sua regiao:
	    tainted heart  -> Jaded Roots (Murcion) e Putrefactory (Ichgahal)
	    darklight heart-> Darklight Core (Vemiath) e Gloom Pillars (Chagorz)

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

	FIX 11/12/2026 (divisao por area): o clone rolava OS DOIS coracoes em
	qualquer um dos 22 monstros. Agora cada monstro so rola o coracao da sua
	regiao (MONSTER_HEARTS). Excecao: "Elder Bloodjaw" nasce em todas as salas
	e rola os dois.

	Item ids (oficial, conferido em tibiagg): 43854 = tainted heart,
	43855 = darklight heart. O items.xml do servidor tinha os dois TROCADOS
	(43854 = darklight heart, 43855 = tainted heart) — corrigido junto.

	Observacao: o coracao NAO vai para o corpo. Para o NPC Altar contar
	(getItemCount) o jogador precisa abrir a Reward Chest e coletar.

	Ajuste fino: HEART_CHANCE (escala 1..100000; 100000 = 100%).
]]
local TAINTED_HEART = 43854
local DARKLIGHT_HEART = 43855
local HEART_CHANCE = 1500 -- 1,5% por coracao por kill (o oficial e raro)
-- "backpack" (padrao): entrega direto no inventario (o cliente do usuario nao
-- manuseia a janela de Reward). "reward": entrega no Reward Container.
-- Nos dois casos, se o backpack estiver cheio o item vai para o Reward Container
-- (nunca e perdido).
local ENTREGA = "backpack"
local DEBUG = true -- loga cada kill de monstro de area (diagnostico)

-- monstro -> coracao(es) que podem cair dele.
-- Jaded Roots (Murcion) e Putrefactory (Ichgahal) = tainted;
-- Darklight Core (Vemiath) e Gloom Pillars (Chagorz) = darklight.
-- (spawns conferidos em data-otservbr-global/world/otservbr-monster.xml)
local MONSTER_HEARTS = {
	-- Jaded Roots / Putrefactory (tainted heart)
	["Mycobiontic Beetle"] = { TAINTED_HEART },
	["Bloated Man-Maggot"] = { TAINTED_HEART },
	["Oozing Corpus"] = { TAINTED_HEART },
	["Sopping Corpus"] = { TAINTED_HEART },
	["Oozing Carcass"] = { TAINTED_HEART },
	["Sopping Carcass"] = { TAINTED_HEART },
	["Rotten Man-Maggot"] = { TAINTED_HEART },
	["Meandering Mushroom"] = { TAINTED_HEART },
	["Mushroom"] = { TAINTED_HEART }, -- invocado por Murcion e Ichgahal
	["Echo Of Murcion"] = { TAINTED_HEART },
	["Echo Of Ichgahal"] = { TAINTED_HEART },
	-- Darklight Core / Gloom Pillars (darklight heart)
	["Darklight Construct"] = { DARKLIGHT_HEART },
	["Darklight Emitter"] = { DARKLIGHT_HEART },
	["Darklight Matter"] = { DARKLIGHT_HEART },
	["Darklight Source"] = { DARKLIGHT_HEART },
	["Darklight Striker"] = { DARKLIGHT_HEART },
	["Wandering Pillar"] = { DARKLIGHT_HEART },
	["Walking Pillar"] = { DARKLIGHT_HEART },
	["Converter"] = { DARKLIGHT_HEART },
	["Echo Of Vemiath"] = { DARKLIGHT_HEART },
	["Echo Of Chagorz"] = { DARKLIGHT_HEART },
	-- nasce em todas as salas de boss: rola os dois
	["Elder Bloodjaw"] = { TAINTED_HEART, DARKLIGHT_HEART },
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
	if not mType then
		return
	end
	local hearts = MONSTER_HEARTS[mType:getName()]
	if not hearts then
		return
	end
	if DEBUG then
		logger.info("[rotten-debug] {} morreu (corpse={}, owner={})", mType:getName(),
			tostring(corpse), tostring(corpse:getCorpseOwner()))
	end

	local player = Player(corpse:getCorpseOwner())
	if not player then
		if DEBUG then logger.info("[rotten-debug] sem Player para o corpse owner") end
		return
	end

	-- condicao oficial: pelo menos 1 taint
	local taints = player:kv():scoped("rotten-blood-quest"):get("taints") or 0
	if taints < 1 then
		if DEBUG then logger.info("[rotten-debug] {} taint={} (sem drop)", player:getName(), taints) end
		return
	end

	local bag = nil
	local function entrega(itemId)
		local roll = math.random(1, 100000)
		if DEBUG then
			logger.info("[rotten-debug] roll={} chance={} item={}", roll, HEART_CHANCE, itemId)
		end
		if roll > HEART_CHANCE then
			return
		end

		local nome = ItemType(itemId):getName()

		-- 1) caminho do backpack (padrao): addItem com canDropOnMap=false, para
		-- que "sem espaco" vire nil e a gente consiga fazer fallback pro reward.
		if ENTREGA == "backpack" then
			local item = player:addItem(itemId, 1, false)
			if item then
				player:sendTextMessage(MESSAGE_LOOT,
					nome .. " caiu de " .. mType:getName() .. " no seu inventario.")
				logger.info("[rotten-hearts] {} dropou {} para {} (inventario)", mType:getName(),
					nome, player:getName())
				return
			end
			if DEBUG then
				logger.info("[rotten-debug] backpack sem espaco -> fallback para o reward")
			end
		end

		-- 2) reward container (modo "reward", ou fallback do backpack cheio)
		if not bag then
			bag = rewardDoDia(player)
		end
		if not bag then
			logger.warn("[rotten-hearts] sem reward container para {}", player:getName())
			player:sendTextMessage(MESSAGE_EVENT_ADVANCE,
				"Sem espaco no inventario e sem Reward Container: " .. nome .. " ficou pendente.")
			return
		end
		local added = player:addItemBatchToPaginedContainer(bag, itemId, 1)
		if added and added > 0 then
			player:sendTextMessage(MESSAGE_LOOT,
				nome .. " caiu de " .. mType:getName() ..
				" e foi para o Reward Container (use !claimhearts).")
			logger.info("[rotten-hearts] {} dropou {} para {} (reward)", mType:getName(),
				nome, player:getName())
		elseif DEBUG then
			logger.info("[rotten-debug] roll passou mas added={} (item {})", tostring(added), itemId)
		end
	end

	for _, itemId in ipairs(hearts) do
		entrega(itemId)
	end
end

callback:register()
