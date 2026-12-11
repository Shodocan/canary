-- Salva o servidor ANTES de encerrar (SIGTERM / docker restart), para nao perder progresso.
local saveOnShutdown = GlobalEvent("SaveOnShutdown")
function saveOnShutdown.onShutdown()
    local ok, err = pcall(function() saveServer() end)
    if ok then
        print("[save-on-shutdown] servidor salvo antes de encerrar")
    else
        print("[save-on-shutdown] falha ao salvar: " .. tostring(err))
    end
    return true
end
saveOnShutdown:register()
