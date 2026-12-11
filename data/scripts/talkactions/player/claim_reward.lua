--[[
	CUSTOM 11/12/2026: "!claimreward" / "!claimrewards" / "!claimhearts" / "!claimheart"

	O cliente do usuario nao mostra/manuseia a janela de Reward (a "reward wall"
	do cliente e para o claim diario), entao TUDO o que cai em `player_rewards`
	(loot de boss com corpse:registerReward(), coracoes do Rotten Blood, etc.)
	ficava preso sem como resgatar.

	!claimreward / !claimrewards -> move TUDO do reward chest para a mochila.
	!claimhearts / !claimheart   -> move so tainted/darklight heart (43854/43855).
	Em ambos: god pode passar o nome de outro jogador online.

	ATENCAO (bug do binding, achado em 11/12): `Player:addItem(id, count, ...)`
	com count > 1 MONTA UMA TABELA e, se UM add falhar, ele retorna cedo e os
	itens restantes nunca sao tentados (o item criado e destruido) — a tabela
	vazia/parcial ainda e "verdadeira" no Lua. Foi assim que 18 coracoes se
	perderam (mochila cheia). Por isso aqui a entrega e feita 1 UNIDADE por vez
	e a remocao do reward usa item:remove(entregues) (nada e perdido).

	Ordem de entrega por unidade: mochila -> depot (chest 1) -> inbox. O que nao
	couber em nenhum FICA no reward e e reportado no chat.
]]
local HEART_SET = { [43854] = true, [43855] = true }

local function entregar1(player, itemId)
	local item = player:addItem(itemId, 1, false) -- false: nao cai no chao
	if item then
		return "inventario"
	end
	local depot = player:getDepotChest(1, true)
	if depot then
		if depot:addItem(itemId, 1) then
			return "depot"
		end
	end
	local inbox = player:getInbox()
	if inbox then
		if inbox:addItem(itemId, 1) then
			return "inbox"
		end
	end
	return nil
end

local function resgatar(player, somenteCoracoes)
	local movidos = {}
	local porDestino = {}
	local presos = {}
	local bagsVazios = {}

	for _, rewardId in ipairs(player:getRewardList() or {}) do
		local bag = player:getReward(rewardId, false)
		if bag then
			for _, item in ipairs(bag:getItems(true) or {}) do
				local id = item:getId()
				if not somenteCoracoes or HEART_SET[id] then
					local count = item:getCount()
					local entregues = 0
					for _ = 1, count do
						local destino = entregar1(player, id)
						if destino then
							entregues = entregues + 1
							movidos[id] = (movidos[id] or 0) + 1
							porDestino[destino] = (porDestino[destino] or 0) + 1
						else
							presos[id] = (presos[id] or 0) + 1
						end
					end
					if entregues == count then
						item:remove()
					elseif entregues > 0 then
						item:remove(entregues)
					end
				end
			end
			if bag:getSize() == 0 then
				bagsVazios[#bagsVazios + 1] = rewardId
			end
		end
	end

	for _, rewardId in ipairs(bagsVazios) do
		local bag = player:getReward(rewardId, false)
		if bag then
			bag:remove()
		end
		player:removeReward(rewardId)
	end

	return movidos, porDestino, presos
end

local function resumo(player, movidos, porDestino, presos, nomeComando)
	local total, totalPreso = 0, 0
	local lista, partes = {}, {}

	for id, count in pairs(movidos) do
		lista[#lista + 1] = id
		total = total + count
	end
	for _, count in pairs(presos) do
		totalPreso = totalPreso + count
	end
	table.sort(lista)
	for _, id in ipairs(lista) do
		partes[#partes + 1] = movidos[id] .. "x " .. ItemType(id):getName()
	end

	if total == 0 then
		if totalPreso > 0 then
			player:sendTextMessage(MESSAGE_EVENT_ADVANCE,
				"Sem espaco (mochila/depot/inbox) para " .. totalPreso ..
				" item(ns): continuam no Reward Container. Libere espaco e use " .. nomeComando .. " de novo.")
		else
			player:sendTextMessage(MESSAGE_EVENT_ADVANCE,
				"Nao ha nada no seu Reward Container para resgatar.")
		end
		return 0
	end

	local destinos = {}
	for destino, count in pairs(porDestino) do
		destinos[#destinos + 1] = count .. " no " .. destino
	end
	table.sort(destinos)

	player:sendTextMessage(MESSAGE_EVENT_ADVANCE, ("Resgatados %d item(ns): %s."):format(total, table.concat(partes, ", ")))
	player:sendTextMessage(MESSAGE_EVENT_ADVANCE, "Destino: " .. table.concat(destinos, ", ") ..
		(totalPreso > 0 and (" | " .. totalPreso .. " sem espaco (ficaram no reward)") or ""))
	logger.info("[claimreward] {} resgatou {} item(ns) ({}) do reward", player:getName(), total,
		table.concat(destinos, ", "))
	return total
end

local function resolverAlvo(player, param)
	param = param and param:trim() or ""
	if param == "" then
		return player
	end
	local outro = Player(param)
	if not outro then
		player:sendTextMessage(MESSAGE_EVENT_ADVANCE, "Player '" .. param .. "' nao encontrado.")
		return nil
	end
	if outro ~= player and player:getGroup():getId() < 6 then
		player:sendTextMessage(MESSAGE_EVENT_ADVANCE, "Somente god pode resgatar o reward de outro jogador.")
		return nil
	end
	return outro
end

local function registrar(palavra, somenteCoracoes)
	local cmd = TalkAction(palavra)
	function cmd.onSay(player, words, param)
		local target = resolverAlvo(player, param)
		if not target then
			return true
		end
		if not somenteCoracoes then
			target:sendTextMessage(MESSAGE_EVENT_ADVANCE, "Resgatando o Reward Container...")
		end
		local movidos, porDestino, presos = resgatar(target, somenteCoracoes)
		resumo(target, movidos, porDestino, presos, palavra)
		return true
	end
	cmd:separator(" ")
	cmd:groupType("normal")
	cmd:register()
end

registrar("!claimreward", false)
registrar("!claimrewards", false)
registrar("!claimhearts", true)
registrar("!claimheart", true)
