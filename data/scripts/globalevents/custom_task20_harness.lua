-- Harness server-side temporario do "task board x20" (2026-12-05).
-- O servidor Canary da VM roda headless: sem GM logado nao existe como digitar
-- /reload. Este GlobalEvent (1x/s) executa /data/task20/payload.lua quando o
-- arquivo gatilho /data/task20/run existe, removendo o gatilho antes de rodar
-- (1 execucao por gatilho). Sem o gatilho ele nao faz absolutamente nada.
--
-- Uso:
--   ssh tibia-server-lan "sudo -n docker exec otbr-server-1 sh -c 'echo run > /data/task20/run'"
--   # 1-2 s depois o resultado esta em /data/task20/result-*.txt e no docker logs
--
-- Instalado por: custom-taskboard20 (ver RELATORIO-CUSTOM.md §22).
local PAYLOAD = "/data/task20/payload.lua"
local TRIGGER = "/data/task20/run"

local harness = GlobalEvent("Task20Harness")

function harness.onThink(interval, lastExecution)
	local trigger = io.open(TRIGGER, "r")
	if not trigger then
		return true
	end
	trigger:close()
	os.remove(TRIGGER)

	local chunk = loadfile(PAYLOAD)
	if not chunk then
		logger.error("[task20] payload invalido: {}", tostring(PAYLOAD))
		return true
	end
	local ok, err = pcall(chunk)
	if ok then
		logger.info("[task20] payload executado com sucesso")
	else
		logger.error("[task20] payload falhou: {}", tostring(err))
	end
	return true
end

harness:interval(1000)
harness:register()
