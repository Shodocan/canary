-- Customizacao task-9 (servidor solo): !bless concede todas as blessings disponiveis (1..8), sem custo
if not CustomSolo then
	dofile(DATA_DIRECTORY .. "/scripts/lib/custom_solo_helpers.lua")
end

local bless = TalkAction("!bless")

function bless.onSay(player, words, param)
	local missing = {}
	for id = 1, 8 do
		if not player:hasBlessing(id) then
			missing[#missing + 1] = id
		end
	end
	if #missing == 0 then
		player:sendTextMessage(MESSAGE_EVENT_ADVANCE, "Voce ja tem todas as blessings.")
		return true
	end
	for _, id in ipairs(missing) do
		player:addBlessing(id, 1)
	end
	player:sendTextMessage(MESSAGE_EVENT_ADVANCE,
		string.format("Voce recebeu %d blessing(s) (todas as disponiveis).", #missing))
	player:getPosition():sendMagicEffect(CONST_ME_HOLYAREA)
	return true
end

bless:separator(" ")
bless:groupType("normal")
bless:register()
