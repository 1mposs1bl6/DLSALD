const UI = require("@s/ui_schema/builder")
const IsBeesmas = require("@s/remotes").IsBeesmas
const Amulets = require("@s/utils/constants/amulets")

return UI.Tab("Combat", "rbxassetid://10734975692", {
	UI.Folder("Combat", {
		--todo demon mask pathfinding
		--[[ UI.Switch("Auto Demon Mask", "demon_mask", false, { Tooltip = "Default mask is located in convert settings" }),
		UI.Dropdown("Demon Mask Whitelist", "demon_mask_wl", {
			"Ant Challenge",
			"Coconut Crab",
			"Commando Chick",
			"King Beetle",
			"Mondo Chick",
			"Robo Party",
			"Snowbear",
			"Stick Bug",
			"Stump Snail",
			"Tunnel Bear",
		}, nil, { Multiple = true, Indent = true, ShowIf = { Id = "demon_mask" } }), ]]

		UI.Switch("Auto Stingers", "stingers", false),
		UI.Dropdown("Stingers Whitelist", "stingers_wl", {
			"Ant Challenge",
			"Coconut Crab",
			"Commando Chick",
			"King Beetle",
			"Mondo Chick",
			"Robo Party",
			"Snowbear",
			"Stick Bug",
			"Stump Snail",
			"Tunnel Bear",
		}, nil, { Multiple = true, Indent = true, ShowIf = { Id = "stingers" } }),

		UI.Switch("Auto Star Saw", "starsaw", false),
		UI.Dropdown("Star Saw Whitelist", "starsaw_wl", {
			"Ant Challenge",
			"Commando Chick",
			"Mondo Chick",
			"Robo Party",
			"Snowbear",
			"Stick Bug",
			"Stump Snail",
		}, nil, { Multiple = true, Indent = true, ShowIf = { Id = "starsaw" } }),
	}, { Enabled = true }),

	UI.Folder("Boss Timers", {
		UI.Label("Commando Chick: Loading", "boss_timer_commando"),
		UI.Label("Coconut Crab: Loading", "boss_timer_crab"),
		UI.Label("Tunnel Bear: Loading", "boss_timer_tunnel_bear"),
		UI.Label("King Beetle: Loading", "boss_timer_king_beetle"),
		UI.Label("Stump Snail: Loading", "boss_timer_snail"),
	}, { Right = true, Enabled_D = true }),

	UI.Folder("Bosses", {
		UI.Switch("Wait For Baby Love", "baby_love", false),
		UI.Switch("Farm Baby Love", "baby_love_farm", false, { Indent = true, ShowIf = { Id = "baby_love" } }),
		UI.Switch("Auto Kill Tunnel Bear", "tunnel_bear", false),
		UI.Switch("Auto Kill King Beetle", "king_beetle", false),
		UI.Switch("Auto King Beetle Amulet", "amulet_kb", false, {
			Tooltip = "Equips a new King Beetle Amulet if it fits your settings and is better than yours. Your old one is gone then.",
		}),
		UI.Switch("Auto Keep Old", "amulet_kb_old", false, {
			Tooltip = "Keeps your amulet when the new one isn't equipped. Otherwise the window stays open until you choose.",
		}),
		UI.Button("Configure Amulet", "amulet_kb_open"),
	}),

	UI.Folder("Monsters", {
		UI.Switch("Auto Avoid Mobs", "avoid_mobs", true),
		UI.Switch("Auto Kill Aphid", "aphid", true),
		UI.Switch("Auto Kill Ladybug", "ladybug", false),
		UI.Switch("Auto Kill Rhino Beetle", "beetle", false),
		UI.Switch("Auto Kill Spider", "spider", false),
		UI.Switch("Auto Kill Mantis", "mantis", false),
		UI.Switch("Auto Kill Scorpion", "scorpion", false),
		UI.Switch("Auto Kill Werewolf", "werewolf", false),
	}),

	UI.Folder("Vicious Bee", {
		UI.Switch("Auto Kill Vicious Bee", "vicious", false),
		UI.Switch("Daily Reward Only", "vicious_daily", false, { Indent = true }),
		UI.Switch("Gifted Vicious Only", "vicious_gifted", false, { Indent = true }),
		UI.Switch("Ignore Daily If Gifted", "vicious_ignore", false, { Indent = true }),
		UI.Slider("Min Level", "vicious_min", 1, 12, 1, { Indent = true }),
		UI.Slider("Max Level", "vicious_max", 1, 12, 12, { Indent = true }),
	}),

	UI.Folder("Windy Bee", {
		UI.Switch("Auto Kill Windy Bee", "windy", false),
		UI.Slider("Min Level", "windy_min", 1, 25, 1, { Indent = true }),
		UI.Slider("Max Level", "windy_max", 1, 25, 25, { Indent = true }),
		UI.Switch("Stop Farming Degraded Loot", "windy_degrade", false, {
			Tooltip = "Stops after the max daily kills until the next day (6:00 UTC)",
		}),
		UI.Slider("Max Daily Kills", "windy_max_kills", 1, 20, 5, { ShowIf = { Id = "windy_degrade" }, Indent = true }),
		UI.Switch("Auto Donate Cloud Vials", "vials_donate", false, {
			Tooltip = "Donates the amount below to the Wind Shrine once you have that many. Auto toys also needs to be enabled",
		}),
		UI.Slider("Amount To Donate", "vials_min", 1, 10, 5, { ShowIf = { Id = "vials_donate" }, Indent = true }),
	}, { Right = true }),

	UI.Folder("Anomalies", {
		UI.Switch("Play Anomalies", "anomalies", false, {
			Tooltip = "Joins every anomaly in your unlocked fields, also ones from other players. Quests which need one are done even with this off (Quests > Play Anomalies).",
		}),
		UI.Switch("Brambles (Rose Field)", "anomaly_brambles", true, { ShowIf = { Id = "anomalies" }, Indent = true }),
		UI.Switch("Sunflower Beams (Sunflower Field)", "anomaly_beams", true, { ShowIf = { Id = "anomalies" }, Indent = true }),
		UI.Switch("Bamboo Shoots (Bamboo Field)", "anomaly_bamboo", true, { ShowIf = { Id = "anomalies" }, Indent = true }),
		UI.Switch("Activate Runes Without A Quest", "anomaly_runes", false, {
			ShowIf = { Id = "anomalies" },
			Indent = true,
			Tooltip = "Starts anomalies when a rune is ready and matches one of your active hive combos. Never uses Rune Shards.",
		}),
		UI.Switch("Collect Anomaly Loot", "anomaly_loot", true, {
			Tooltip = "Stays in the field after an anomaly to pick up everything it dropped.",
		}),
		UI.Switch("Climb Bamboo For The Item", "anomaly_climb", true, {
			Tooltip = "Jumps up the grown Bamboo Shoots to the item at the top.",
		}),
	}, { Right = true }),

	UI.Folder("Stick Bug", {
		UI.Switch("Auto Stick Bug Challenge", "stickbug", false, {
			Tooltip = "Follows Stick Bug through the fields until the 10 minutes are over.",
		}),
		UI.Switch("Start With The Free Entry", "stickbug_free", true, {
			Tooltip = "Every 36 hours. Flies up to him with the Red Cannon, so you need 25 discovered bees and a Glider or Parachute equipped. Also accepts his quest if he has one, the game doesn't let you skip it.",
		}),
		UI.Switch("Start With Tickets (50)", "stickbug_tickets", false, {
			Tooltip = "The game only takes tickets while the free entry is on cooldown, so leave that one on too.",
		}),
		UI.Slider("Max Paid Entries Per Day", "stickbug_max_paid", 1, 10, 1, {
			ShowIf = { Id = "stickbug_tickets" },
			Indent = true,
		}),
		UI.Switch("Join Challenges From Others", "stickbug_join", true),
		UI.Slider("Distance From Stick Bug", "stickbug_distance", 0, 40, 20),
		UI.Switch("Collect Loot After Each Level", "stickbug_loot", true),
		UI.Switch("Destroy Defense Totems", "stickbug_totems", true),
		UI.Switch("Convert When Bag Is Full", "stickbug_convert", true, {
			Tooltip = "You can't get him out of hiding with a full bag, but you miss some time in the fight.",
		}),
		UI.Space(5),

		UI.Switch("Auto Stick Bug Amulet", "amulet_sb", false, {
			Tooltip = "Equips a new Stick Bug Amulet if it fits your settings and is better than yours. Never takes a lower tier. Your old one is gone then.",
		}),
		UI.Switch("Auto Keep Old", "amulet_sb_old", false, {
			Tooltip = "Keeps your amulet when the new one isn't equipped. Otherwise the window stays open until you choose.",
		}),
		UI.Dropdown("Minimum Tier", "amulet_sb_tier", Amulets.StickBugTiers, "Bronze"),
		UI.Button("Configure Amulet", "amulet_sb_open"),
	}, { Right = true }),

	UI.Folder("Coconut Crab", {
		UI.Switch("Auto Kill Coconut Crab", "crab", false),
		UI.Switch("Auto Oil", "crab_oil", false, { Indent = true }),
	}),

	--todo pathfinding commando chick
	--[[ UI.Folder("Commando Chick", {
		UI.Switch("Auto Kill Commando Chick", "commando", false),
		UI.Switch("Respawn When Shell", "commando_shell", true),
		UI.Switch("Help Alt", "commando_help", false),
		--todo alt whitelist
	}), ]]

	UI.Folder("Mondo Chick", {
		UI.Switch("Auto Kill Mondo Chick", "mondo", false, {
			Tooltip = "Goes to the Mountain Top when it spawns, at every full hour. Needs 25 bees. It can't be hurt during Robo Bear's Challenge, so Auto RBC only waits for it between two runs.",
		}),
		UI.Switch("Collect Mondo Chick Loot", "mondo_loot", false),
		UI.Slider("Time To Kill Mondo Chick At (minutes)", "mondo_time", 1, 15, 15, {
			Tooltip = "How many of its 15 minutes are left when you go there. 15 goes right away. It loses health by itself, so less is easier, but gives a weaker blessing.",
		}),
		UI.Switch("Prepare To Kill Mondo Chick", "mondo_prep", false, {
			Tooltip = "Farms on the Mountain Top shortly before it spawns.",
		}),
		UI.Slider("Time Before Spawning (seconds)", "mondo_prep_time", 1, 60, 20),
	}),

	UI.Folder("Stump Snail", {
		UI.Switch("Train Stump Snail", "snail", false),
		UI.Switch("Auto Shell Amulet", "amulet_snail", false, {
			Tooltip = "Equips a new Shell Amulet if it fits your settings and is better than yours. Never takes a lower tier. Your old one is gone then.",
		}),
		UI.Switch("Auto Keep Old", "amulet_snail_old", false, {
			Tooltip = "Keeps your amulet when the new one isn't equipped. Otherwise the window stays open until you choose.",
		}),
		UI.Dropdown("Minimum Tier", "amulet_snail_tier", Amulets.Tiers, "Bronze"),
		UI.Button("Configure Amulet", "amulet_snail_open"),
	}, { Right = true }),

	UI.Folder("Ant Challenge", {
		UI.Switch("Auto Ant Challenge", "ant", false, {
			Tooltip = "Starts it whenever you have an Ant Pass. To only do it for quests, use Farm Ants in Quests instead.",
		}),
		UI.Switch("Auto Buy Ant Pass", "ant_buy_pass", false, {
			Tooltip = "Pays 10 Tickets for every Ant Pass when you have none and the free dispenser isn't ready.",
		}),
		UI.Switch("Auto Ant Amulet", "amulet_ant", false, {
			Tooltip = "Equips a new Ant Amulet if it fits your settings and is better than yours. Never takes a lower tier. Your old one is gone then.",
		}),
		UI.Switch("Auto Keep Old", "amulet_ant_old", false, {
			Tooltip = "Keeps your amulet when the new one isn't equipped. Otherwise you have to choose before the next challenge starts.",
		}),
		UI.Dropdown("Minimum Tier", "amulet_ant_tier", Amulets.Tiers, "Bronze"),
		UI.Button("Configure Amulet", "amulet_ant_open"),
	}, { Right = true }),

	UI.Folder("Beesmas", {
		UI.Switch("Auto Snowbear", "snowbear", false),
		UI.Switch("Auto Robo Party", "roboparty", false),
		UI.Switch("Auto Spawn Robo Party", "roboparty_spawn", false, {
			Indent = true,
			ShowIf = { Id = "roboparty" },
		}),
		UI.Dropdown("Mobs To Kill", "roboparty_mobs_bl", {
			"Party Cogmower",
			"Party Cogturret",
			"Party Mechsquito",
			"Party Mega Mechsquito",
		}, nil, { Multiple = true, Blacklist = true, Indent = true, ShowIf = { Id = "roboparty" } }),
	}, { Right = true, ShowIf = { Id = IsBeesmas } }),
})
