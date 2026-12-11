-- Customizacao (servidor solo): helpers compartilhados
-- Carregado por custom_solo_login.lua e custom_commands.lua via dofile().
--
-- SPELLS: a lista por vocacao e GERADA a partir do datapack por
-- tools/gen-spells.py (arquivo custom_solo_spells.lua, neste mesmo diretorio).
-- Quando o datapack mudar (upgrade do Canary, patch de spells), rode de novo:
--     python3 tools/gen-spells.py --deploy
-- A tabela embutida abaixo (CustomSoloSpellsBuiltin) e apenas FALLBACK para o
-- caso do arquivo gerado nao existir (o servidor nao fica sem auto-learn).
if CustomSolo and CustomSolo.loaded then
	return
end

CustomSolo = { loaded = true }

-- 1) carrega a lista gerada do datapack (mesmo diretorio deste arquivo)
CustomSoloSpellsGeneratedFile = DATA_DIRECTORY .. "/scripts/lib/custom_solo_spells.lua"
do
	local ok, err = pcall(dofile, CustomSoloSpellsGeneratedFile)
	if not ok then
		logger.warn("[custom-solo] lista gerada nao carregou ({}); usando fallback embutido.", tostring(err))
	end
end

-- 2) fallback embutido (lista antiga) -- so usado se o arquivo gerado faltar
CustomSoloSpellsBuiltin = {
	sorcerer = {
		"Animate Dead Rune",
		"Apprentice's Strike",
		"Avatar of Storm",
		"Blank Rune",
		"Buzz",
		"Cancel Magic Shield",
		"Conjure Wand of Darkness",
		"Creature Illusion",
		"Cure Poison",
		"Curse",
		"Death Strike",
		"Destroy Field Rune",
		"Disintegrate Rune",
		"Electrify",
		"Enchant Party",
		"Enchant Staff",
		"Energy Beam",
		"Energy Bomb Rune",
		"Energy Field Rune",
		"Energy Strike",
		"Energy Wall Rune",
		"Energy Wave",
		"Explosion Rune",
		"Expose Weakness",
		"Find Fiend",
		"Find Person",
		"Fire Bomb Rune",
		"Fire Field Rune",
		"Fire Wall Rune",
		"Fire Wave",
		"Fireball Rune",
		"Flame Strike",
		"Great Death Beam",
		"Great Energy Beam",
		"Great Fire Wave",
		"Great Fireball Rune",
		"Great Light",
		"Haste",
		"Heavy Magic Missile Rune",
		"Hell's Core",
		"House Door List",
		"House Guest List",
		"House Kick",
		"House Subowner List",
		"Ice Strike",
		"Ignite",
		"Intense Healing",
		"Invisibility",
		"Levitate",
		"Light",
		"Light Healing",
		"Light Magic Missile Rune",
		"Light Stone Shower Rune",
		"Lightest Missile Rune",
		"Lightning",
		"Magic Patch",
		"Magic Rope",
		"Magic Shield",
		"Magic Wall Rune",
		"Poison Field Rune",
		"Poison Wall Rune",
		"Rage of the Skies",
		"Restoration",
		"Sap Strength",
		"Scorch",
		"Soulfire Rune",
		"Stalagmite Rune",
		"Strong Energy Strike",
		"Strong Flame Strike",
		"Strong Haste",
		"Sudden Death Rune",
		"Summon Creature",
		"Summon Sorcerer Familiar",
		"Terra Strike",
		"Thunderstorm Rune",
		"Ultimate Energy Strike",
		"Ultimate Flame Strike",
		"Ultimate Healing",
		"Ultimate Light"
	},
	druid = {
		"Animate Dead Rune",
		"Apprentice's Strike",
		"Avalanche Rune",
		"Avatar of Nature",
		"Blank Rune",
		"Cancel Magic Shield",
		"Chameleon Rune",
		"Chill Out",
		"Convince Creature Rune",
		"Creature Illusion",
		"Cure Bleeding",
		"Cure Burning",
		"Cure Electrification",
		"Cure Poison",
		"Cure Poison Rune",
		"Destroy Field Rune",
		"Disintegrate Rune",
		"Energy Field Rune",
		"Energy Strike",
		"Energy Wall Rune",
		"Envenom",
		"Eternal Winter",
		"Explosion Rune",
		"Find Fiend",
		"Find Person",
		"Fire Bomb Rune",
		"Fire Field Rune",
		"Fire Wall Rune",
		"Flame Strike",
		"Food",
		"Great Light",
		"Haste",
		"Heal Friend",
		"Heal Party",
		"Heavy Magic Missile Rune",
		"House Door List",
		"House Guest List",
		"House Kick",
		"House Subowner List",
		"Ice Burst",
		"Ice Strike",
		"Ice Wave",
		"Icicle Rune",
		"Intense Healing",
		"Intense Healing Rune",
		"Invisibility",
		"Levitate",
		"Light",
		"Light Healing",
		"Light Magic Missile Rune",
		"Light Stone Shower Rune",
		"Lightest Missile Rune",
		"Magic Patch",
		"Magic Rope",
		"Magic Shield",
		"Mass Healing",
		"Mud Attack",
		"Nature's Embrace",
		"Paralyze Rune",
		"Physical Strike",
		"Poison Bomb Rune",
		"Poison Field Rune",
		"Poison Wall Rune",
		"Restoration",
		"Soulfire Rune",
		"Stalagmite Rune",
		"Stone Shower Rune",
		"Strong Haste",
		"Strong Ice Strike",
		"Strong Ice Wave",
		"Strong Terra Strike",
		"Summon Creature",
		"Summon Druid Familiar",
		"Terra Burst",
		"Terra Strike",
		"Terra Wave",
		"Ultimate Healing",
		"Ultimate Healing Rune",
		"Ultimate Ice Strike",
		"Ultimate Light",
		"Ultimate Terra Strike",
		"Wild Growth Rune",
		"Wrath of Nature"
	},
	paladin = {
		"Arrow Call",
		"Avatar of Light",
		"Blank Rune",
		"Cancel Invisibility",
		"Conjure Arrow",
		"Conjure Bolt",
		"Conjure Explosive Arrow",
		"Conjure Piercing Bolt",
		"Conjure Poisoned Arrow",
		"Conjure Power Bolt",
		"Conjure Royal Star",
		"Conjure Sniper Arrow",
		"Cure Curse",
		"Cure Poison",
		"Destroy Field Rune",
		"Disintegrate Rune",
		"Divine Caldera",
		"Divine Dazzle",
		"Divine Empowerment",
		"Divine Grenade",
		"Divine Healing",
		"Divine Missile",
		"Enchant Spear",
		"Ethereal Spear",
		"Find Fiend",
		"Find Person",
		"Great Light",
		"Haste",
		"Holy Flash",
		"Holy Missile Rune",
		"House Door List",
		"House Guest List",
		"House Kick",
		"House Subowner List",
		"Intense Healing",
		"Intense Recovery",
		"Lesser Ethereal Spear",
		"Levitate",
		"Light",
		"Light Healing",
		"Magic Patch",
		"Magic Rope",
		"Protect Party",
		"Recovery",
		"Salvation",
		"Sharpshooter",
		"Strong Ethereal Spear",
		"Summon Paladin Familiar",
		"Swift Foot"
	},
	knight = {
		"Annihilation",
		"Avatar of Steel",
		"Berserk",
		"Blood Rage",
		"Bruise Bane",
		"Brutal Strike",
		"Challenge",
		"Charge",
		"Chivalrous Challenge",
		"Cure Bleeding",
		"Cure Poison",
		"Executioner's Throw",
		"Fair Wound Cleansing",
		"Fierce Berserk",
		"Find Fiend",
		"Find Person",
		"Front Sweep",
		"Great Light",
		"Groundshaker",
		"Haste",
		"House Door List",
		"House Guest List",
		"House Kick",
		"House Subowner List",
		"Inflict Wound",
		"Intense Recovery",
		"Intense Wound Cleansing",
		"Lesser Front Sweep",
		"Levitate",
		"Light",
		"Magic Rope",
		"Protector",
		"Recovery",
		"Summon Knight Familiar",
		"Train Party",
		"Whirlwind Throw",
		"Wound Cleansing"
	},
	monk = {
		"Avatar of Balance",
		"Balanced Brawl",
		"Chained Penance",
		"Cure Poison",
		"Destroy Field Rune",
		"Devastating Knockout",
		"Disintegrate Rune",
		"Double Jab",
		"Enlighten Party",
		"Find Fiend",
		"Find Person",
		"Flurry of Blows",
		"Focus Harmony",
		"Focus Serenity",
		"Forceful Uppercut",
		"Great Light",
		"Greater Flurry of Blows",
		"Greater Tiger Clash",
		"Haste",
		"House Door List",
		"House Guest List",
		"House Kick",
		"House Subowner List",
		"Inflict Wound",
		"Intense Healing",
		"Levitate",
		"Light",
		"Light Healing",
		"Magic Patch",
		"Magic Rope",
		"Mass Spirit Mend",
		"Mentor Other",
		"Monk familiar",
		"Mystic Repulse",
		"Restore Balance",
		"Spirit Mend",
		"Spiritual Outburst",
		"Strong Haste",
		"Sweeping Takedown",
		"Swift Jab",
		"Tiger Clash",
		"Virtue of Harmony",
		"Virtue of Justice",
		"Virtue of Sustain"
	},}

if type(CustomSoloSpells) ~= "table" then
	CustomSoloSpells = CustomSoloSpellsBuiltin
	CustomSoloSpellsSource = "fallback embutido (arquivo gerado ausente)"
else
	CustomSoloSpellsSource = CustomSoloSpellsSource or "datapack (gerado por tools/gen-spells.py)"
	CustomSoloSpellsGeneratedAt = CustomSoloSpellsGeneratedAt or "desconhecido"
end

-- Mapa nome-da-vocacao -> vocacao base (para aprender spells)
CustomSolo.vocationBase = {
	["sorcerer"] = "sorcerer",
	["master sorcerer"] = "sorcerer",
	["druid"] = "druid",
	["elder druid"] = "druid",
	["paladin"] = "paladin",
	["royal paladin"] = "paladin",
	["knight"] = "knight",
	["elite knight"] = "knight",
	["monk"] = "monk",
	["exalted monk"] = "monk",
}

-- Storages de "Access" do datapack (doors/portais/areas liberadas)
CustomSolo.accessStorages = {
	[40638] = 2,
	[40830] = 1,
	[40833] = 1,
	[40834] = 1,
	[40843] = 1,
	[41689] = 1,
	[41912] = 1,
	[41950] = 1,
	[41994] = 5,
	[41995] = 1,
	[41996] = 1,
	[41997] = 1,
	[41998] = 1,
	[41999] = 1,
	[42000] = 1,
	[42001] = 1,
	[42002] = 1,
	[42612] = 1,
	[42702] = 1,
	[43890] = 1,
	[43891] = 1,
	[43892] = 1,
	[45209] = 1,
	[45213] = 1,
	[45217] = 1,
	[45457] = 1,
	[45465] = 1,
	[45472] = 1,
	[45473] = 1,
	[45474] = 1,
	[45475] = 1,
	[45476] = 1,
	[45477] = 1,
	[45478] = 1,
	[45487] = 1,
	[45488] = 1,
	[45497] = 1,
	[45652] = 1,
	[45656] = 1,
	[45663] = 1,
	[45664] = 1,
	[45665] = 1,
	[45674] = 1,
	[45675] = 1,
	[45676] = 1,
	[45677] = 1,
	[45678] = 1,
	[45684] = 1,
	[45695] = 1,
	[45698] = 1,
	[45764] = 1,
	[46030] = 1,
	[46926] = 1,
	[47220] = 1,
	[47402] = 1,
	[47403] = 1,
	[47601] = 1,
	[47952] = 1,
	[50403] = 1,
}


-- Spells da vocacao do jogador, segundo a lista carregada (datapack ou fallback).
function CustomSolo.getVocationSpells(player)
	local vocation = player:getVocation()
	if not vocation then
		return nil, nil
	end
	local base = CustomSolo.vocationBase[vocation:getName():lower()]
	if not base or not CustomSoloSpells[base] then
		return nil, base
	end
	return CustomSoloSpells[base], base
end

-- Aprende todas as spells da vocacao do jogador (idempotente: hasLearnedSpell -> learnSpell).
-- Retorna: quantidade aprendida agora, lista com os nomes aprendidos agora, vocacao base.
function CustomSolo.learnAllSpells(player)
	local list, base = CustomSolo.getVocationSpells(player)
	if not list then
		return 0, {}, base
	end
	local learned = {}
	for _, spellName in ipairs(list) do
		if not player:hasLearnedSpell(spellName) then
			player:learnSpell(spellName)
			learned[#learned + 1] = spellName
		end
	end
	return #learned, learned, base
end

-- Linhas do comando !spells: resumo + faltando + lista da vocacao (com nivel).
-- A lista e quebrada em linhas de ~100 caracteres (limite pratico do chat).
function CustomSolo.buildSpellReport(player)
	local list, base = CustomSolo.getVocationSpells(player)
	if not list then
		return { "Spells: vocacao sem lista (veja o log do servidor)." }
	end
	local learnedCount = 0
	local missing = {}
	for _, spellName in ipairs(list) do
		if player:hasLearnedSpell(spellName) then
			learnedCount = learnedCount + 1
		else
			missing[#missing + 1] = spellName
		end
	end
	local lines = {}
	lines[#lines + 1] = string.format(
		"Spells %s: %d no datapack | %d aprendida(s) | %d faltando (fonte: %s)",
		base, #list, learnedCount, #missing, tostring(CustomSoloSpellsSource))
	if #missing > 0 then
		lines[#lines + 1] = "FALTANDO: " .. table.concat(missing, ", ")
	end
	local current = ""
	for _, spellName in ipairs(list) do
		local meta = CustomSoloSpellMeta and CustomSoloSpellMeta[spellName]
		local entry = spellName
		if meta and meta.level then
			entry = string.format("%s(%d)", spellName, meta.level)
		end
		if #current + #entry + 2 > 100 then
			lines[#lines + 1] = current
			current = ""
		end
		current = (current == "" and entry) or (current .. ", " .. entry)
	end
	if current ~= "" then
		lines[#lines + 1] = current
	end
	return lines
end

-- Storage key valida: numero inteiro > 0 (o C++ rejeita 0/nil como "Storage key is nil")
local function isValidStorageKey(key)
	return type(key) == "number" and key > 0 and key % 1 == 0
end

-- Completa todas as quests do catalogo (missoes -> endValue) + storages de acesso.
-- Idempotente: so aumenta o valor (nunca regride progresso).
function CustomSolo.completeQuests(player)
	local touched = 0
	local wanted = {}
	local skipped = 0
	if Quests then
		for _questId, quest in pairs(Quests) do
			if quest.missions then
				for _missionId, mission in pairs(quest.missions) do
					local key = mission.storageId
					local value = mission.endValue
					if key ~= nil and value ~= nil and value >= 0 then
						if isValidStorageKey(key) then
							if not wanted[key] or value > wanted[key] then
								wanted[key] = value
							end
						else
							skipped = skipped + 1
							if skipped <= 5 then
								logger.warn("[custom-solo] storage invalido ignorado: quest='{}' mission='{}' key={} ({}), endValue={}",
									tostring(quest.name), tostring(mission.name or mission.missionId), tostring(key), type(key), tostring(value))
							end
						end
					end
				end
			end
			if quest.startStorageId ~= nil and quest.startStorageValue ~= nil and quest.startStorageValue >= 0 then
				local key, value = quest.startStorageId, quest.startStorageValue
				if isValidStorageKey(key) then
					if not wanted[key] or value > wanted[key] then
						wanted[key] = value
					end
				else
					skipped = skipped + 1
					if skipped <= 5 then
						logger.warn("[custom-solo] storage inicial invalido ignorado: quest='{}' key={} ({})",
							tostring(quest.name), tostring(key), type(key))
					end
				end
			end
		end
	end
	if skipped > 0 then
		logger.warn("[custom-solo] {} storage(s) invalido(s) ignorado(s) no catalogo de quests.", skipped)
	end
	for key, value in pairs(wanted) do
		if player:getStorageValue(key) < value then
			player:setStorageValue(key, value)
			touched = touched + 1
		end
	end
	local accessSet = 0
	for key, value in pairs(CustomSolo.accessStorages) do
		if player:getStorageValue(key) ~= value then
			player:setStorageValue(key, value)
			touched = touched + 1
			accessSet = accessSet + 1
		end
	end
	if accessSet > 0 then
		logger.info("[custom-solo] {} storage(s) de acesso/travel ajustado(s).", accessSet)
	end
	return touched
end
