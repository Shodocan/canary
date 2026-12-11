-- Harness server-side da task-32 (auditoria de sistemas: imbuement, bestiary/charm,
-- market, houses, inbox). Mesmo padrao do custom_task20_harness.lua, mas com gatilho
-- e payload proprios para nao conflitar com os outros agentes (op.txt compartilhado).
--
-- Uso:
--   ssh tibia-server-lan "sudo -n docker exec otbr-server-1 sh -c \
--     'echo \"sy-base\" > /data/sys32/op.txt; echo run > /data/sys32/run'"
--   # ~2 s depois o resultado esta em /data/sys32/result.txt e no docker logs ([sys32])
--
-- Blindado: TODO o corpo do onThink roda sob pcall (nada de "Lua Script Error"
-- escapando) e o erro do loadfile e logado com o texto.
--
-- Instalado por: systems-rest-r1 (task-32).
local PAYLOAD = "/data/sys32/payload.lua"
local TRIGGER = "/data/sys32/run"

local harness = GlobalEvent("Sys32Harness")

local function body()
	local trigger = io.open(TRIGGER, "r")
	if not trigger then
		return
	end
	trigger:close()
	os.remove(TRIGGER)

	local chunk, loadErr = loadfile(PAYLOAD)
	if not chunk then
		logger.error("[sys32] payload invalido: {} ({})", tostring(PAYLOAD), tostring(loadErr))
		return
	end

	local ok, err = pcall(chunk)
	if ok then
		logger.info("[sys32] payload executado com sucesso")
	else
		logger.error("[sys32] payload falhou: {}", tostring(err))
	end
end

function harness.onThink(interval, lastExecution)
	local ok, err = pcall(body)
	if not ok then
		logger.error("[sys32] harness falhou: {}", tostring(err))
	end
	return true
end

harness:interval(1000)
harness:register()
