dofile(DATA_DIRECTORY .. "/lib/quests/bigfoot_burden.lua")
dofile(DATA_DIRECTORY .. "/lib/quests/demon_oak.lua")
dofile(DATA_DIRECTORY .. "/lib/quests/grimvale.lua")
dofile(DATA_DIRECTORY .. "/lib/quests/grave_danger.lua")
dofile(DATA_DIRECTORY .. "/lib/quests/killing_in_the_name_of.lua")
dofile(DATA_DIRECTORY .. "/lib/quests/svargrond_arena.lua")
dofile(DATA_DIRECTORY .. "/lib/quests/the_cursed_crystal.lua")
dofile(DATA_DIRECTORY .. "/lib/quests/the_queen_of_the_banshees.lua")
dofile(DATA_DIRECTORY .. "/lib/quests/soul_war.lua")
dofile(DATA_DIRECTORY .. "/lib/quests/their_masters_voice.lua")
dofile(DATA_DIRECTORY .. "/lib/quests/the_primal_ordeal.lua")

-- Rotten Blood / Bakragore's Taint (taint-mechanic-r1, 11/12/2026).
-- O arquivo vive em scripts/lib (carregado com isLib = dofile por arquivo),
-- mas o dofile aqui e' redundancia barata: garante o carregamento do global
-- RottenBloodTaints mesmo se a ordem de load mudar. O proprio arquivo tem
-- guarda (`if RottenBloodTaints then return end`), entao nao carrega 2x.
dofile(DATA_DIRECTORY .. "/scripts/lib/rotten_blood_taints.lua")
