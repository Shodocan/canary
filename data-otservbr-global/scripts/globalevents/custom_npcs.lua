-- Customizacao task-9 (servidor solo): spawn dos NPCs customizados perto do temple de Thais
local customNpcSpawn = GlobalEvent("CustomSoloNpcs")

local NPCS = {
	{ name = "Imbuement Broker", positions = {
		{ 32367, 32240, 7 }, { 32371, 32240, 7 }, { 32369, 32238, 7 }, { 32366, 32242, 7 },
		{ 32372, 32242, 7 }, { 32364, 32241, 7 }, { 32374, 32241, 7 }, { 32369, 32244, 7 },
		{ 32362, 32238, 7 }, { 32376, 32244, 7 },
	} },
	{ name = "Supply Broker", positions = {
		{ 32368, 32242, 7 }, { 32370, 32242, 7 }, { 32370, 32238, 7 }, { 32368, 32238, 7 },
		{ 32366, 32240, 7 }, { 32372, 32240, 7 }, { 32364, 32239, 7 }, { 32374, 32243, 7 },
		{ 32362, 32244, 7 }, { 32376, 32238, 7 },
	} },
	{ name = "Teleport Broker", positions = {
		{ 32371, 32241, 7 }, { 32367, 32239, 7 }, { 32370, 32244, 7 }, { 32372, 32239, 7 },
		{ 32366, 32239, 7 }, { 32373, 32241, 7 }, { 32368, 32244, 7 }, { 32370, 32237, 7 },
	} },
	{ name = "Auctioneer", positions = {
		{ 32369, 32243, 7 }, { 32367, 32243, 7 }, { 32371, 32243, 7 }, { 32369, 32239, 7 },
		{ 32367, 32238, 7 }, { 32371, 32238, 7 }, { 32365, 32244, 7 }, { 32373, 32238, 7 },
		{ 32365, 32238, 7 }, { 32373, 32244, 7 },
	} },
}

function customNpcSpawn.onStartup()
	for _, cfg in ipairs(NPCS) do
		local placed = false
		for _, coords in ipairs(cfg.positions) do
			local position = Position(coords[1], coords[2], coords[3])
			local npc = Game.createNpc(cfg.name, position)
			if npc then
				logger.info("[custom-solo] NPC '{}' spawnado em {},{},{}", cfg.name, coords[1], coords[2], coords[3])
				placed = true
				break
			end
		end
		if not placed then
			logger.error("[custom-solo] NAO foi possivel spawnar o NPC '{}' perto do temple de Thais", cfg.name)
		end
	end
	return true
end

customNpcSpawn:register()
