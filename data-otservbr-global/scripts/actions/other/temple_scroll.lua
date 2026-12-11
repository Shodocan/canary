-- Customizacao task-9 (servidor solo): TEMPLE TELEPORTER
-- Item: 25718 "temple teleport scroll" (use o item).
-- Diferenca do original: NAO bloqueia em combate (o original exigia PZ e negava em fight).
local templeScroll = Action()

function templeScroll.onUse(player, item, fromPosition, target, toPosition, isHotkey)
	local town = player:getTown()
	local destination = town and town:getTemplePosition() or Position(32369, 32241, 7)
	fromPosition:sendMagicEffect(CONST_ME_TELEPORT)
	player:teleportTo(destination)
	player:getPosition():sendMagicEffect(CONST_ME_TELEPORT)
	player:sendTextMessage(MESSAGE_EVENT_ADVANCE, "Voce foi teleportado para o temple.")
	-- Customizacao task-9: teleporter infinito (nao remove o item)
	-- item:remove()
	return true
end

templeScroll:id(25718)
templeScroll:register()
