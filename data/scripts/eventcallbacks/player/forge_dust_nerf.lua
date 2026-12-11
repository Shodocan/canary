--[[
	FORGE DUST 10x MENOS (pedido do usuario, 08/12/2026).

	O dust da Exaltation Forge e dado pelo C++ no kill (nao tem config no
	config.lua e nao passa pelo loot do datapack), entao a reducao e feita aqui:
	a cada kill medimos quanto o jogador GANHOU de dust e removemos 90%, deixando
	1/10 (minimo 1 por kill).

	O snapshot por jogador e atualizado no fim de cada kill; ganhos por outro
	caminho (quest, boosted, comando) entram no proximo delta e tambem sao
	reduzidos — que e o desejado ("as dusts vao dropar 10x menos").

	Para ajustar: mude DUST_DIVISOR (10 = 10x menos).
]]
local DUST_DIVISOR = 10

local snapshot = {}

local callback = EventCallback("ForgeDustNerfOnKill")

function callback.playerOnKill(player, monster)
	if not player or not monster then
		return
	end
	local guid = player:getGuid()
	local agora = player:getForgeDusts()
	local antes = snapshot[guid]
	if antes then
		local dado = agora - antes
		if dado > 0 then
			local manter = math.floor(dado / DUST_DIVISOR)
			if manter < 1 then manter = 1 end
			if dado > manter then
				player:removeForgeDusts(dado - manter)
			end
		end
	end
	snapshot[guid] = player:getForgeDusts()
end

callback:register()
