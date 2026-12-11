--[[
	Bloodjaw -- criatura do efeito 2 da Bakragore's Taint (Rotten Blood).

	OFICIAL (https://tibia.gg/en/wiki/bloodjaw, 11/12/2026):
	  40.000 HP, 24.000 XP, armor 124, melee + Inflicts Root + Inflicts Fear +
	  Life Drain (ring/ball/beam), vive nas QUATRO areas (Jaded Roots,
	  Putrefactory, Gloom Pillars, Darklight Core).
	Mecanica (https://tibia.gg/en/wiki/rotten-blood): "Dying creatures can
	  respawn as Bloodjaws (more HP/damage, XP, no loot)".

	O tipo "Elder Bloodjaw" (86.000 HP, 0 XP, summonado pelo Bakragore) e'
	OUTRA criatura; esta e' a que nasce no lugar da criatura morta (spawn em
	data/scripts/eventcallbacks/monster/rotten_blood_bloodjaw.lua).

	Corpse: reaproveita 43669 ("a dead elder bloodjaw") -- nao existe um item
	"dead bloodjaw" no items.xml e reaproveitar evita mexer no client.
	Loot: vazio (oficial: nao da loot). O coracao do Rotten Blood NAO e' loot
	de corpo (vem pelo Reward Container, rotten_blood_hearts.lua).
]]
local mType = Game.createMonsterType("Bloodjaw")
local monster = {}

monster.description = "a bloodjaw"
monster.experience = 24000
monster.outfit = {
	lookType = 1628,
	lookHead = 0,
	lookBody = 0,
	lookLegs = 0,
	lookFeet = 0,
	lookAddons = 0,
	lookMount = 0,
}

monster.health = 40000
monster.maxHealth = 40000
monster.race = "undead"
monster.corpse = 43669
monster.speed = 200
monster.manaCost = 0

monster.changeTarget = {
	interval = 4000,
	chance = 10,
}

monster.strategiesTarget = {
	nearest = 80,
	health = 10,
	damage = 10,
}

monster.flags = {
	summonable = false,
	attackable = true,
	hostile = true,
	convinceable = false,
	pushable = false,
	rewardBoss = false,
	illusionable = false,
	canPushItems = true,
	canPushCreatures = true,
	staticAttackChance = 90,
	targetDistance = 1,
	runHealth = 0,
	healthHidden = false,
	isBlockable = false,
	canWalkOnEnergy = true,
	canWalkOnFire = true,
	canWalkOnPoison = true,
}

monster.light = {
	level = 0,
	color = 0,
}

monster.voices = {
	interval = 5000,
	chance = 10,
	{ text = "SHWAARR!", yell = false },
	{ text = "SHWAARP!", yell = false },
}

monster.loot = {}

monster.attacks = {
	{ name = "melee", interval = 2000, chance = 100, minDamage = 0, maxDamage = -420 },
	{ name = "root", interval = 2000, chance = 12, target = true },
	{ name = "fear", interval = 2500, chance = 10, target = true },
	{ name = "combat", interval = 2000, chance = 18, type = COMBAT_LIFEDRAIN, minDamage = -120, maxDamage = -260, radius = 4, effect = CONST_ME_MAGIC_GREEN, target = false },
	{ name = "combat", interval = 2000, chance = 12, type = COMBAT_LIFEDRAIN, minDamage = -180, maxDamage = -340, length = 5, spread = 0, effect = CONST_ME_MAGIC_GREEN, target = false },
}

monster.defenses = {
	defense = 100,
	armor = 124,
}

monster.elements = {
	{ type = COMBAT_PHYSICALDAMAGE, percent = 0 },
	{ type = COMBAT_ENERGYDAMAGE, percent = 0 },
	{ type = COMBAT_EARTHDAMAGE, percent = 0 },
	{ type = COMBAT_FIREDAMAGE, percent = 0 },
	{ type = COMBAT_LIFEDRAIN, percent = 0 },
	{ type = COMBAT_MANADRAIN, percent = 0 },
	{ type = COMBAT_DROWNDAMAGE, percent = 0 },
	{ type = COMBAT_ICEDAMAGE, percent = 0 },
	{ type = COMBAT_HOLYDAMAGE, percent = 0 },
	{ type = COMBAT_DEATHDAMAGE, percent = 0 },
}

monster.immunities = {
	{ type = "paralyze", condition = true },
	{ type = "outfit", condition = false },
	{ type = "invisible", condition = true },
	{ type = "bleed", condition = false },
}

mType:register(monster)
