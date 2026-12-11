-- CUSTOM (2026-12-07): categoria "Solo Charm Points" na Game Store (Tibia Coins).
-- Compra -> data/libs/gamestore/purchases.lua:processCharmPointsPurchase ->
-- player:addCharmPoints(count). Preco base: 250 coins por 100 charm points
-- (2,5 coins por ponto); os pacotes maiores tem desconto.
return {
	icons = { "Charm_Expansion_Offer.png" },
	name = "Solo Charm Points",
	rookgaard = true,
	state = GameStore.States.STATE_NONE,
	offers = {
		{
			icons = { "Charm_Expansion_Offer.png" },
			name = "Charm Points (100)",
			price = 250,
			id = GameStore.SubActions.CHARM_POINTS_100,
			count = 100,
			description = "<i>Charm points sao a moeda do Bestiary: cada charm rune custa pontos para ser desbloqueada.</i>\n\n{character}\n{info} 100 charm points creditados na hora\n{info} preco base: 2,5 Tibia Coins por ponto",
			type = GameStore.OfferTypes.OFFER_TYPE_CHARM_POINTS,
		},
		{
			icons = { "Charm_Expansion_Offer.png" },
			name = "Charm Points (500)",
			price = 1150,
			id = GameStore.SubActions.CHARM_POINTS_500,
			count = 500,
			description = "<i>Pacote de 500 charm points com 8% de desconto.</i>\n\n{character}\n{info} 500 charm points creditados na hora\n{info} 2,3 Tibia Coins por ponto",
			type = GameStore.OfferTypes.OFFER_TYPE_CHARM_POINTS,
		},
		{
			icons = { "Charm_Expansion_Offer.png" },
			name = "Charm Points (2000)",
			price = 4000,
			id = GameStore.SubActions.CHARM_POINTS_2000,
			count = 2000,
			description = "<i>Pacote de 2.000 charm points com 20% de desconto.</i>\n\n{character}\n{info} 2.000 charm points creditados na hora\n{info} 2 Tibia Coins por ponto",
			type = GameStore.OfferTypes.OFFER_TYPE_CHARM_POINTS,
		},
	},
}
