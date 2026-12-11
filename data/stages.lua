-- Customizacao de rates (tabela "Balrog") — 11/12/2026, a pedido do usuario.
-- EXPERIENCE (stages por level; um unico tier aberto em 1001+):
--   1-100=10x | 101-200=20x | 201-300=40x | 301-500=60x | 501-1000=80x | 1001+=200x
-- SKILL: 1000000x para todos os levels (tier unico aberto)
-- MAGIC LEVEL: 1500000x para todos os levels (tier unico aberto)
-- Loot continua no rateLoot do config x evento do EventsScheduler (nao usa stages).
-- Aplicado no LOGIN por getRateFromTable (data/libs/functions/functions.lua), chamado de
-- data-otservbr-global/scripts/creaturescripts/others/custom_solo_login.lua.
-- Exige restart do servidor (data/core.lua faz dofile no boot).
-- Backup do arquivo anterior: /canary/backup-stages-20261211-050234/stages.lua
-- As faixas sao contiguas (sem buraco nem sobreposicao) e so o ultimo tier nao tem maxlevel.

experienceStages = {
	{ minlevel = 1, maxlevel = 100, multiplier = 10 },
	{ minlevel = 101, maxlevel = 200, multiplier = 20 },
	{ minlevel = 201, maxlevel = 300, multiplier = 40 },
	{ minlevel = 301, maxlevel = 500, multiplier = 60 },
	{ minlevel = 501, maxlevel = 1000, multiplier = 80 },
	{ minlevel = 1001, multiplier = 200 },
}

skillsStages = {
	{ minlevel = 1, multiplier = 1000000 },
}

magicLevelStages = {
	{ minlevel = 0, multiplier = 1500000 },
}
