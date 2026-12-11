--[[
	Rotten Blood: morte dos 4 bosses (Murcion, Vemiath, Chagorz, Ichgahal) e do
	Bakragore.

	OFICIAL (https://tibia.gg/en/wiki/rotten-blood, 11/12/2026):
	  - cada boss derrotado aplica UMA maldicao (taint) a cada membro do grupo,
	    sempre na MESMA ordem, independente de qual boss morreu;
	  - sao 5 maldicoes: as 4 normais (dos filhos) + a 5a final ("final taint"),
	    concedida pelo Bakragore e persistente;
	  - "A Bloodshade can clear your taints ({manage}) once every 68 hours";
	  - derrotar o Bakragore zera as maldicoes NORMAIS e concede a final.

	FIX 11/12/2026 (este arquivo):
	  - o teto era `math.min(...,4)` e a UI dizia N/4, entao o 5o estado (final,
	    total 5) nao existia no servidor;
	  - o estado virou { taints (0..4) + finalTaint (0/1) } com total = N/5
	    (lib RottenBloodTaints);
	  - a janela de 68 h comeca na 1a maldicao do ciclo (`firstTaint`) e o NPC
	    A Bloodshade passa a limpar (bloodshade_rotten.lua);
	  - a janela de 20 h POR BOSS continua: as duas coexistem e sao coisas
	    diferentes (20 h = reabrir o lever daquele boss; 68 h = limpar as
	    maldicoes pelo NPC). O comportamento antigo de "ja no teto, nada
	    aconteceu" agora sai dito na tela.
]]
local TR = RottenBloodTaints

local bossesRottenBlood = CreatureEvent("RottenBloodBossDeath")
function bossesRottenBlood.onDeath(creature)
	local bossName = creature:getName():lower()
	if not table.contains({ "murcion", "chagorz", "ichgahal", "vemiath" }, bossName) then
		return false
	end

	onDeathForDamagingPlayers(creature, function(creature, player)
		local now = os.time()
		local kv = TR.kv(player)
		local scoped = kv:scoped(bossName)
		local cooldown = scoped:get("cooldown") or 0

		if cooldown > now then
			player:sendTextMessage(MESSAGE_EVENT_ADVANCE,
				bossName:titleCase() .. " is still on cooldown (" ..
				string.format("%.0f", (cooldown - now) / 3600) .. "h) - no taint from this kill.")
			return
		end

		scoped:set("cooldown", now + 20 * 60 * 60)

		local regular, final, total = TR.state(player)
		local before = total
		local gained = false
		if regular < TR.MAX_REGULAR then
			regular = regular + 1
			kv:set("taints", regular)
			total = regular + final
			TR.markFirstTaint(kv)
			gained = true
		end

		logger.info("[rotten-taint] {} killed by {}: taints {} -> {} (regular={}, final={})",
			bossName, player:getName(), before, total, regular, final)

		local bossTitle = bossName:titleCase()
		if gained and total >= TR.MAX then
			player:sendTextMessage(MESSAGE_EVENT_ADVANCE,
				"You gained a taint from " .. bossTitle .. " (" .. total .. "/" .. TR.MAX ..
				"). You already hold the fifth and final taint - all four curses are amplified.")
		elseif gained and total >= TR.MAX_REGULAR and final == 0 then
			player:sendTextMessage(MESSAGE_EVENT_ADVANCE,
				"You gained a taint from " .. bossTitle .. " (" .. total .. "/" .. TR.MAX ..
				"). The four regular taints are complete and all four boss windows are open: " ..
				"you may now face Bakragore at the entrance in the Rotten Blood area.")
		elseif gained then
			player:sendTextMessage(MESSAGE_EVENT_ADVANCE,
				"You gained a taint from " .. bossTitle .. " (" .. total .. "/" .. TR.MAX .. ").")
		else
			player:sendTextMessage(MESSAGE_EVENT_ADVANCE,
				bossTitle .. " defeated: your four regular taints were already complete, so the " ..
				"counter stays at " .. total .. "/" .. TR.MAX .. ". This kill refreshed " ..
				bossTitle .. "'s 20 h window - defeat the other bosses listed at the Bakragore " ..
				"entrance so all four windows are open at once.")
		end
	end)

	return true
end

bossesRottenBlood:register()

-------------- Bakragore OnDeath --------------
local bakragoreOnDeath = CreatureEvent("RottenBloodBakragoreDeath")
function bakragoreOnDeath.onDeath(creature)
	local bossName = creature:getName():lower()
	if bossName ~= "bakragore" then
		return false
	end

	onDeathForDamagingPlayers(creature, function(creature, player)
		local kv = TR.kv(player)
		local checkBoss = kv:get(bossName) or false
		if not checkBoss then
			kv:set(bossName, true)
			if not player:hasOutfit("1663") or not player:hasOutfit("1662") then
				player:addOutfitAddon("1663", 1)
				player:addOutfitAddon("1662", 1)
				player:sendTextMessage(MESSAGE_EVENT_ADVANCE, "Congratulations! You have won a Decaying Defender Outfit.")
			end
		end

		-- OFICIAL: derrotar o Bakragore zera as normais e concede a 5a final,
		-- que e' persistente. O total fica em 1/5 (so' a final).
		local regular, final, total = TR.state(player)
		local had = total
		kv:set("taints", 0)
		kv:set("firstTaint", 0)
		if final < 1 then
			final = 1
			kv:set("finalTaint", 1)
		end

		logger.info("[rotten-taint] bakragore killed by {}: total {} -> {} (regular={}, final={})",
			player:getName(), had, final, 0, final)

		if had > 0 then
			player:sendTextMessage(MESSAGE_EVENT_ADVANCE,
				"Bakragore consumed your " .. regular .. " regular taint(s) and conferred the " ..
				"fifth and final taint, which is permanent: you are at " ..
				final .. "/" .. TR.MAX ..
				". Defeat the four bosses again to reach " .. TR.MAX .. "/" .. TR.MAX .. ".")
		end
	end)

	return true
end

bakragoreOnDeath:register()
