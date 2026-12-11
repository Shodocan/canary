--[[
	CUSTOM (agent-73 / 2026-12-07): "tier up crystal" (item 49909).

	Sobe +1 TIER de uma armadura usando a MESMA API do Exaltation Forge do C++:
	    Item:getTier()            -> src/items/item.cpp:605  (atributo TIER; 0 se ausente)
	    Item:setTier(tier + 1)   -> src/items/item.cpp:619  (so aplica se
	                                 items[id].upgradeClassification > 0 e
	                                 tier <= config forgeMaxItemTier)
	    Item:getClassification()  -> items[id].upgradeClassification (>0 = forjavel)
	O limite vem de configKeys.FORGE_MAX_ITEM_TIER (config.lua: forgeMaxItemTier = 10).

	Regras:
	  * alvo: peca EQUIPADA que possa subir (armadura, perneira, bota, capacete,
	    escudo, arma) ou a primeira peca FORJAVEL da mochila (containers
	    aninhados ate 6 niveis); alvo explicito tem prioridade;
	  * qualquer peca com classificacao de forge (upgradeclassification > 0);
	  * recusa com mensagem clara se: nao tem armadura, nao e forjavel
	    (sem upgradeclassification), ou ja esta no tier maximo;
	  * consome 1 unidade do cristal (stackable) no uso bem-sucedido;
	  * NAO mexe nas taxas da forja (forgeBaseSuccessRate/forgeBonusSuccessRate/
	    forgeTierLossReduction/forgeMaxDust) nem no dust x20.
]]

local TIER_UP_ITEM_ID = 49909
local DEFAULT_MAX_TIER = 10
local MAX_CONTAINER_DEPTH = 6

local function getMaxTier()
	local configured = configManager.getNumber(configKeys.FORGE_MAX_ITEM_TIER)
	if configured and configured > 0 then
		return configured
	end
	return DEFAULT_MAX_TIER
end

-- FORJAVEL = qualquer peca com classificacao de forge (o tier vale para
-- armadura, perneira, bota, capacete, escudo, arma...), NAO so o slot armor.
-- O filtro real e getClassification() > 0; o slottype armor deixava perneira e
-- bota de fora (relatado pelo usuario, 08/12/2026).
local function isForjavel(item)
	if not item then
		return false
	end
	local itemType = ItemType(item:getId())
	if not itemType then
		return false
	end
	return item:getClassification() > 0
end
local isArmor = isForjavel

local function findArmorInContainer(container, depth)
	if not container or depth > MAX_CONTAINER_DEPTH then
		return nil, nil
	end
	local items = container:getItems()
	if not items then
		return nil, nil
	end
	for _, item in ipairs(items) do
		if item:isContainer() then
			local found, foundContainer = findArmorInContainer(item, depth + 1)
			if found then
				return found, foundContainer
			end
		elseif isArmor(item) then
			return item, container
		end
	end
	return nil, nil
end

-- retorna armor, container (container = nil quando a armadura esta equipada)
local function findArmor(player)
	local equipped = player:getSlotItem(CONST_SLOT_ARMOR)
	if equipped and isArmor(equipped) then
		return equipped, nil
	end
	local backpack = player:getSlotItem(CONST_SLOT_BACKPACK)
	if not backpack then
		return nil, nil
	end
	return findArmorInContainer(backpack, 0)
end

local tierUp = Action()

function tierUp.onUse(player, item, fromPosition, target, toPosition, isHotkey)
	-- ESCOLHA da armadura (08/12/2026): o jogador usa o cristal pelo hotkey (sem
	-- "use with"), entao o script acha SOZINHO uma armadura que POSSA subir.
	-- Ordem: alvo explicito (se o servidor mandar) -> armadura equipada (se ainda
	-- pode subir) -> primeira armadura da mochila que PODE subir.  Antes ele
	-- parava na equipada e, com ela no tier 10, respondia "ja esta no tier
	-- maximo" mesmo havendo outra armadura forjavel na mochila.
	-- LIMITE de tier por CLASSIFICACAO (regra do usuario, 08/12/2026):
	-- classificacao 4 -> teto do servidor (10); classificacao N (1..3) -> N+1.
	-- Ex.: peca classe 3 vai ate tier 4; classe 2 ate 3; classe 1 ate 2.
	local function maxTierDoItem(it)
		local cls = it and it:getClassification() or 0
		if cls <= 0 then return 0 end
		if cls >= 4 then return getMaxTier() end
		return cls + 1
	end

	local function podeSubir(it)
		if not it or not isForjavel(it) then return false end
		local teto = maxTierDoItem(it)
		if teto <= 0 then return false end
		return it:getTier() < teto
	end

	local function varre(cont, depth)
		if not cont or depth > MAX_CONTAINER_DEPTH then return nil, nil end
		local items = cont:getItems()
		if not items then return nil, nil end
		for _, it in ipairs(items) do
			if it:isContainer() then
				local f, fc = varre(it, depth + 1)
				if f then return f, fc end
			elseif podeSubir(it) then
				return it, cont
			end
		end
		return nil, nil
	end

	-- O `target` chega como TABLE (nao Item userdata) quando o jogador usa o
	-- cristal NUM item: medido no log (`target.getId=false`).  Aceita os dois
	-- formatos: userdata com getId OU table com uid/itemid (Item(uid)).
	local alvo = nil
	if target then
		if target.getId then
			alvo = target
		elseif target.uid and target.itemid then
			alvo = Item(target.uid)
		end
	end
	local armor, container
	if alvo and alvo.getId and alvo:getId() ~= item:getId() and isForjavel(alvo) then
		armor = alvo
		local parent = alvo.getParent and alvo:getParent() or nil
		if parent and parent.isContainer and parent:isContainer() then
			container = parent
		end
	end
	if not armor then
		-- 1) peca EQUIPADA de MENOR TIER que ainda possa subir (empate: ordem
		--    dos slots).  Assim as pecas sobem "juntas", 1 nivel por vez, e
		--    quem chega ao proprio teto fica para tras (regra do usuario).
		local slots = { CONST_SLOT_ARMOR, CONST_SLOT_LEGS, CONST_SLOT_FEET,
		                CONST_SLOT_HEAD, CONST_SLOT_LEFT, CONST_SLOT_RIGHT,
		                CONST_SLOT_AMMO, CONST_SLOT_NECKLACE }
		local melhorTier = nil
		for _, sl in ipairs(slots) do
			local it = player:getSlotItem(sl)
			if podeSubir(it) then
				local t = it:getTier()
				if not melhorTier or t < melhorTier then
					melhorTier = t
					armor = it
				end
			end
		end
	end
	if not armor then
		-- 2) nenhuma equipada pode subir: peca de MENOR tier na mochila
		local backpack = player:getSlotItem(CONST_SLOT_BACKPACK)
		local melhor = nil
		local function varreMenor(cont, depth)
			if not cont or depth > MAX_CONTAINER_DEPTH then return end
			local items = cont:getItems()
			if not items then return end
			for _, it in ipairs(items) do
				if it:isContainer() then
					varreMenor(it, depth + 1)
				elseif podeSubir(it) then
					if not melhor or it:getTier() < melhor:getTier() then
						melhor = it
						container = cont
					end
				end
			end
		end
		varreMenor(backpack, 0)
		armor = melhor
	end
	if not armor then
		-- 3) nada pode subir: usa uma equipada so para a mensagem de recusa
		armor = player:getSlotItem(CONST_SLOT_ARMOR)
	end
	logger.info(string.format("[tierup] escolhida=%s tier=%s teto=%s classe=%s",
		armor and armor:getName() or "nil",
		armor and tostring(armor:getTier()) or "-",
		armor and tostring(maxTierDoItem(armor)) or "-",
		armor and tostring(armor:getClassification()) or "-"))
	if not armor then
		player:sendCancelMessage("Use o tier up crystal com uma armadura equipada ou na mochila.")
		return true
	end

	if armor:getClassification() <= 0 then
		player:sendCancelMessage(string.format("%s nao pode receber tier (sem classificacao de forge).", armor:getName()))
		return true
	end

	local tier = armor:getTier()
	local limit = getMaxTier()
	local tetoItem = maxTierDoItem(armor)
	if tier >= tetoItem then
		player:sendCancelMessage(string.format("%s ja esta no tier maximo dela (%d, classe %d).",
			armor:getName(), tetoItem, armor:getClassification()))
		return true
	end

	armor:setTier(tier + 1)
	local newTier = armor:getTier()
	if newTier ~= tier + 1 then
		player:sendCancelMessage("Nao foi possivel subir o tier desta armadura.")
		return true
	end

	item:remove(1)

	-- atualiza o item no cliente quando ele esta num container (o tier vai no
	-- pacote do item - ProtocolGame::AddItem, msg.addByte(item->getTier())).
	if container then
		player:sendUpdateContainer(container)
	end

	player:sendTextMessage(MESSAGE_EVENT_ADVANCE, string.format("Tier up! %s: tier %d -> %d.", armor:getName(), tier, newTier))
	-- "You see ..." com o bonus de atributo do tier (ex.: "Tier: 1 (0.45% Ruse)")
	player:sendTextMessage(MESSAGE_LOOK, "You see " .. armor:getDescription(0))
	return true
end

tierUp:id(TIER_UP_ITEM_ID)
tierUp:register()
