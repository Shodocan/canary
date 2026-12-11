-- Harness server-side do cashshop71 (charm points na store + rewards x20).
-- O servidor Canary da VM roda headless: sem GM logado nao existe como digitar
-- /reload. Este GlobalEvent (2x/s) executa /data/cash71/payload.lua quando o
-- arquivo gatilho /data/cash71/run existe, removendo o gatilho antes de rodar
-- (1 execucao por gatilho). Sem o gatilho ele nao faz absolutamente nada.
--
-- Uso:
--   ssh tibia-server-lan "sudo -n docker exec otbr-server-1 sh -c 'echo dump > /data/cash71/cmd.txt; echo run > /data/cash71/run'"
--   docker exec otbr-server-1 cat /data/cash71/out.txt
--
-- Instalado por: custom-cashshop71 (ver RELATORIO-CUSTOM.md §3/§4).
local PAYLOAD = "/data/cash71/payload.lua"
local TRIGGER = "/data/cash71/run"

local harness = GlobalEvent("Cash71Harness")

function harness.onThink(interval, lastExecution)
	local trigger = io.open(TRIGGER, "r")
	if not trigger then
		return true
	end
	trigger:close()
	os.remove(TRIGGER)

	local chunk = loadfile(PAYLOAD)
	if not chunk then
		logger.error("[cash71] payload invalido: {}", tostring(PAYLOAD))
		return true
	end
	local ok, err = pcall(chunk)
	if ok then
		logger.info("[cash71] payload executado com sucesso")
	else
		logger.error("[cash71] payload falhou: {}", tostring(err))
	end
	return true
end

harness:interval(500)
harness:register()
