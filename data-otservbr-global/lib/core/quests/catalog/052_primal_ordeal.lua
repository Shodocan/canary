local PO = Storage.Quest.U12_90.PrimalOrdeal

local function progress(value, total)
	return string.format("%d/%d", math.min(math.max(value or 0, 0), total), total)
end

local quest = {
	name = "Primal Ordeal",
	startStorageId = PO.QuestLine,
	startStorageValue = 1,
	endStorageId = PO.Bosses.ThePrimalMenaceKilled,
	endStorageValue = 1,
	missions = {
		[1] = {
			name = "The Island that time forgot!",
			storageId = PO.Missions.Enlist,
			missionId = 1,
			startValue = 1,
			endValue = 3,
			states = {
				[1] = "Gnomcruiter conscripted you into the gnomish expedition corps. Take the steamboat in Cormaya and ask Gurbasch for a passage to Gnomprona, then report to Gnominer.",
				[2] = "You arrived on Gnomprona. Report to Gnominer south of the landing site.",
				[3] = "You joined operation challenger on Gnomprona.",
			},
		},
		[2] = {
			name = "Fairy Trails!",
			storageId = PO.Missions.FairyTrails,
			missionId = 2,
			startValue = 1,
			endValue = 3,
			states = {
				[1] = function(player)
					return string.format("Buy a candy lure from Gnomfurry and use it on the seven lazyfairies: three in the tunnels beneath the ore wagons and four in the hunting grounds above them.\n\nFairies paid: %s", progress(player:getStorageValue(PO.Progress.FairiesPaid), 7))
				end,
				[2] = "All seven lazyfairies are back at work. Report to Gnominer.",
				[3] = "The lazyfairies are working again.",
			},
		},
		[3] = {
			name = "Raiders of the Lost Flame!",
			storageId = PO.Missions.RaidersLostFlame,
			missionId = 3,
			startValue = 1,
			endValue = 3,
			states = {
				[1] = function(player)
					return string.format("Bring three charges from the primal flame at excavation site Moss to the gnomish extraction device.\n\nCharges delivered: %s", progress(player:getStorageValue(PO.Progress.MossCharges), 3))
				end,
				[2] = "The extraction device is fully charged. Report to Gnominer.",
				[3] = "You recovered the lost primal flame.",
			},
		},
		[4] = {
			name = "Not Catching Fire!",
			storageId = PO.Missions.NotCatchingFire,
			missionId = 4,
			startValue = 1,
			endValue = 3,
			states = {
				[1] = "Reach the gnomish device at the far end of excavation site Firefoot. A vent that bursts into flames throws you back to the start.",
				[2] = "You crossed the vents. Report to Gnominer.",
				[3] = "You crossed the Firefoot vents unharmed.",
			},
		},
		[5] = {
			name = "In the Heat of the Fight",
			storageId = PO.Missions.HeatOfTheFight,
			missionId = 5,
			startValue = 1,
			endValue = 3,
			states = {
				[1] = function(player)
					return string.format("Charge up at the gnomish device of site GT-M-01 and shatter the three lesser magma crystals.\n\nCrystals shattered: %s", progress(player:getStorageValue(PO.Progress.HeatCrystals), 3))
				end,
				[2] = "All lesser magma crystals are shattered. Report to Gnominer.",
				[3] = "You stabilised site GT-M-01.",
			},
		},
		[6] = {
			name = "Snakes on a Plain!",
			storageId = PO.Missions.SnakesOnAPlain,
			missionId = 6,
			startValue = 1,
			endValue = 3,
			states = {
				[1] = "Travel to Marapur and ask the Nagging Naga about the {artifact} the gnomes need.",
				[2] = "The Nagging Naga handed you the artefact. Report to Gnominer.",
				[3] = "You obtained the naga artefact.",
			},
		},
		[7] = {
			name = "Resonating the Stone!",
			storageId = PO.Missions.ResonatingTheStone,
			missionId = 7,
			startValue = 1,
			endValue = 3,
			states = {
				[1] = function(player)
					return string.format("Use a charged flame on a cooled crystal, absorb the flame that appears and deposit the charge on the large crystal plate in the testing area.\n\nCharges deposited: %s", progress(player:getStorageValue(PO.Progress.ResonanceCharge), 10))
				end,
				[2] = "The crystal plate resonates steadily. Report to Gnominer.",
				[3] = "You helped the resonating crew.",
			},
		},
		[8] = {
			name = "Magmageddon!",
			storageId = PO.Missions.Magmageddon,
			missionId = 8,
			startValue = 1,
			endValue = 3,
			states = {
				[1] = "Enter the volcano with up to four companions and defeat the Magma Bubble. Keep every monster away from the gnomish crystallomancer.",
				[2] = "The Magma Bubble is defeated. Report to Gnominer.",
				[3] = "You defeated the Magma Bubble and received the Fire-Fighter outfit.",
			},
		},
		[9] = {
			name = "The Primal Menace",
			storageId = PO.Missions.PrimalMenace,
			missionId = 9,
			startValue = 1,
			endValue = 3,
			states = {
				[1] = "Ask Gnomadness for a hazard level and defeat The Primal Menace to raise your hazard qualification.",
				[2] = "The Primal Menace is defeated. Report to Gnominer.",
				[3] = "You bested The Primal Menace and raised your hazard cap.",
			},
		},
	},
}

return quest
