const UI = require("@s/ui_schema/builder")
const Field = require("@s/movement/field")
const QuestPlanters = require("@s/utils/constants/planters/quest_planters")
const IsBeesmas = require("@s/remotes").IsBeesmas
const XmasQuests = require("@s/features/xmas_quests")

return UI.Tab("Quests", "rbxassetid://10709781824", {
	UI.Folder("Quests", {
		UI.Switch("Auto Complete Quests", "quest_enabled", false),
		UI.Dropdown("Auto Claim Quests", "quest_claim", {
			"Bee Bear",
			"Black Bear",
			"Brown Bear",
			"Bucko Bee",
			"Dapper Bear",
			"Honey Bee",
			"Mother Bear",
			"Onett",
			"Panda Bear",
			"Polar Bear",
			"Riley Bee",
			"Science Bear",
			"Spirit Bear",
		}, nil, { Multiple = true }),
	}, { Enabled = true }),

	UI.Folder("Quest Settings", {
		UI.Dropdown("Best Blue Field", "quest_best_blue_field", nil, "Auto", {
			Field = true,
			Start = "Auto",
			Width = 250,
			Values = Field.ListBlue,
		}),
		UI.Dropdown("Best Red Field", "quest_best_red_field", nil, "Auto", {
			Field = true,
			Start = "Auto",
			Width = 250,
			Values = Field.ListRed,
		}),
		UI.Dropdown("Best White Field", "quest_best_white_field", nil, "Auto", {
			Field = true,
			Start = "Auto",
			Width = 250,
			Values = Field.ListWhite,
		}),

		UI.Dropdown("Goo Method", "quest_goo_method", {
			"Passive",
			"Gumdrops",
		}, "Gumdrops"),

		UI.Switch("Auto Beesmas Quests (All NPCs)", "quest_xmas_all", false, {
			ShowIf = { Id = IsBeesmas },
			Tooltip = "Accepts and claims Beesmas quests from all NPCs and does the tasks it can. Other tasks are listed in the console. Quests that take your stickers are never claimed.",
		}),
		UI.Dropdown("Only These Beesmas Quests", "quest_xmas_pick", nil, nil, {
			ShowIf = { Id = IsBeesmas },
			Multiple = true,
			Full = true,
			Values = XmasQuests.List,
		}),
		UI.Label("Pick none to do all of them", nil, { ShowIf = { Id = IsBeesmas }, Indent = true }),
		UI.Switch("Give Presents To NPCs", "quest_presents", true, { ShowIf = { Id = IsBeesmas } }),
		UI.Switch("Do Xmas Quests", "quest_xmas", false, { ShowIf = { Id = IsBeesmas } }),
		UI.Switch("Prioritise Xmas Quests", "quest_xmas_prio", false, { ShowIf = { Id = IsBeesmas } }),
		UI.Switch("Farm Pollen", "quest_pollen", true),
		UI.Switch("Farm Goo", "quest_goo", true),
		UI.Switch("Farm Tokens & Items", "quest_passive", true, {
			Tooltip = "Honey, tokens and items that drop while farming, like snowflakes and treats.",
		}),
		UI.Switch("Farm Mobs", "quest_mobs", true),
		UI.Switch("Farm Ants", "quest_ants", false, {
			Tooltip = "Does the Ant Challenge while a quest needs ants or pollen from their field. This uses the settings in Combat > Ant Challenge.",
		}),
		UI.Switch("Farm Rage Tokens", "quest_rage_tokens", true),
		UI.Switch("Farm Puffshrooms", "quest_puffs", true),

		UI.Switch("Farm Petals", "quest_petals", false),
		UI.Switch("Farm Near Blooms", "quest_near_blooms", false, { Indent = true }),
		UI.Slider("Min Seconds In A Quest Field", "quest_min_stay", 0, 300, 90, {
			Tooltip = "Stays at least this long before going to a better field. If it came for a bloom, it stays until that's gone and can then go to the next one.",
		}),

		UI.Switch("Catch Lobs", "quest_lobs", true, {
			Tooltip = "Catches every lob while a quest needs them, even the ones switched off in Farming.",
		}),
		UI.Switch("Activate Runes", "quest_runes", true, {
			Tooltip = "Presses runes which are ready and match one of your active hive combos. Never uses Rune Shards.",
		}),

		UI.Switch("Play Anomalies", "quest_anomalies", true, {
			Tooltip = "Plays an anomaly while a quest needs it, like defeating Brambles. Settings are in Combat > Anomalies.",
		}),

		UI.Switch("Do Duped Tokens", "quest_duped_tokens", false),
		UI.Switch("Do Wind Shrine", "quest_windshrine", false, {
			Tooltip = "Donates what a quest asks for once you have all of it. Never donates Gold, Diamond, Mythic or Star items or Tickets.",
		}),
		UI.Switch("Do Memory Match", "quest_memory_match", true),
		UI.Switch("Share Jelly Beans", "quest_share_beans", false),
		UI.Switch("Craft Items", "quest_craft", false, {
			Tooltip = "Uses the Blender while a quest asks you to craft something. Every item takes 5 minutes. Never speeds it up with Tickets.",
		}),
		UI.Dropdown("Craft", "quest_craft_item", {
			"Gumdrops",
			"Moon Charm",
			"Red Extract",
			"Blue Extract",
			"Enzymes",
			"Oil",
			"Glue",
		}, "Gumdrops", { ShowIf = { Id = "quest_craft" } }),
		UI.Switch("Use Items", "quest_items", false),
		UI.Switch("Use Toys", "quest_toys", false),
		UI.Switch("Use Tools", "quest_tools", false, {
			Tooltip = "Equips the tool a quest asks for if you own it, once no other quest needs a field. Your old one is equipped again afterwards.",
		}),

		UI.Switch("Plant Planters", "quest_planters", false),
		UI.Dropdown("Allowed Planters", "quest_allowed_planters", QuestPlanters, nil, {
			ShowIf = { Id = "quest_planters" },
			Planter = true,
			Multiple = true,
			Width = 250,
		}),
		UI.Switch("Don't Harvest Smoking", "quest_planters_ignore_smoking", false, {
			ShowIf = { Id = "quest_planters" },
		}),

		UI.Switch("Prioritise Bears", "quest_bear_priority", false, {
			Tooltip = "Does the quests of the bears you turned on in the list below first, the highest number wins.",
		}),
		UI.Button("Configure Bear Priority", "quest_bear_priority_open"),
	}, { Right = true, Enabled_D = true }),

	UI.Folder("Main Quest Toggles", {
		UI.Switch("Auto Bee Bear", "quest_beebear", false, { ShowIf = { Id = IsBeesmas } }),
		UI.Switch("Auto Gummy Bear", "quest_gummybear", false, { ShowIf = { Id = IsBeesmas } }),
		--todo pathfinding stick bug
		--UI.Switch("Auto Stick Bug", "quest_stickbug", false, { ShowIf = { Id = IsBeesmas } }),
		UI.Switch("Auto Black Bear", "quest_blackbear", false),
		UI.Switch("Auto Mother Bear", "quest_motherbear", false),
		UI.Switch("Auto Panda Bear", "quest_pandabear", false),
		UI.Switch("Auto Science Bear", "quest_sciencebear", false),
		UI.Switch("Auto Dapper Bear", "quest_dapperbear", false),
		UI.Switch("Auto Onett", "quest_onett", false),
		UI.Switch("Auto Spirit Bear", "quest_spiritbear", false),
	}),

	UI.Folder("Repeatable Quest Toggles", {
		UI.Switch("Auto Black Bear", "quest_blackbear2", false),
		UI.Switch("Auto Brown Bear", "quest_brownbear", false),
		UI.Switch("Auto Bucko Bee", "quest_buckobee", false),
		UI.Switch("Auto Riley Bee", "quest_rileybee", false),
		UI.Switch("Auto Honey Bee", "quest_honeybee", false),
		UI.Switch("Auto Polar Bear", "quest_polarbear", false),
	}),

	UI.Folder("Feed Settings", {
		UI.Switch("Feed Bees", "quest_feed_bees", false),
		UI.Switch("Level Up Bees", "quest_level_bees", false, {
			Tooltip = "Feeds your treats to the bees which are closest to the level a quest asks for.",
		}),
		UI.Switch("Purchase Treats To Level Up", "quest_treats", false, {
			Tooltip = "A treat costs 10,000 honey. High levels need thousands of them.",
		}),
		UI.Slider("Max Honey For Treats (%)", "quest_treats_max", 1, 100, 5, {
			Indent = true,
			ShowIf = { Id = "quest_treats" },
			Tooltip = "Never spends more than this part of your honey on treats until you restart the script.",
		}),
		UI.Switch("Use Royal Jelly", "quest_rj", false),

		UI.Dropdown("Allowed Bees To RJ", "quest_rj_bee_bl", {
			"BasicBee",
			"BomberBee",
			"BraveBee",
			"BumbleBee",
			"CoolBee",
			"HastyBee",
			"LookerBee",
			"RadBee",
			"RascalBee",
			"StubbornBee",
		}, nil, { Multiple = true, Blacklist = true }),
	}, { Right = true }),
})
