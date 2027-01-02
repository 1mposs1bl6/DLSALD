const CreateSettings = require("@s/ui_modals/settings")
const Blooms, Petals = unpack(require("@s/ui_modals/schema/petal_priorities"))
const Stacker, Discard = unpack(require("@s/ui_modals/schema/stickers"))

const CreateSwitchList = require("@s/ui_modals/switch_list")

const AmuletKinds = require("@s/utils/constants/amulets").List
const AmuletTabs = require("@s/ui_modals/schema/amulets")
const Ant, Cog, KingBeetle, Shell, StickBug, Moon, Star = unpack(AmuletTabs)

--- By the id of their switch
const Amulets = {}
for i, kind in AmuletKinds do
	Amulets[kind.ID] = CreateSettings(
		AmuletTabs[i],
		"Turn on every buff you're fine with. The new amulet needs one of them from each group unless you ask for more, groups with nothing on don't matter.",
		true
	)
end

return {
	--no ui schema
	Changelogs = require("@s/ui_modals/changelogs"),

	DupedTokens = require("@s/ui_modals/duped_tokens"),
	PriorityTokens = require("@s/ui_modals/priority_tokens"),
	FarmPriorities = require("@s/ui_modals/farm_priorities"),

	Materials = require("@s/ui_modals/materials"),
	MemoryMatch = require("@s/ui_modals/memory_match"),
	Stickers = require("@s/ui_modals/stickers"),

	Blooms = CreateSettings(Blooms),
	Lobs = CreateSettings(require("@s/ui_modals/schema/lobs")),
	Petals = CreateSettings(Petals),
	Smiley = CreateSettings(
		require("@s/ui_modals/schema/smiley"),
		"Will always collect if smiley expires in less than 6 seconds"
	),

	Amulets = Amulets,
	RBCUpgrades = CreateSwitchList(
		require("@s/ui_modals/schema/rbc_upgrades"),
		"Only buys the upgrades which are on here, in any round you don't skip."
	),
	RBCMaterials = CreateSwitchList(
		require("@s/ui_modals/schema/rbc_materials"),
		"Only used while farming in a round, never outside of the challenge."
	),

	Schemas = {
		Blooms,
		Ant,
		Cog,
		KingBeetle,
		Shell,
		StickBug,
		Moon,
		Star,
		require("@s/ui_modals/schema/duped_tokens"),
		require("@s/ui_modals/schema/farm_priorities"),
		require("@s/ui_modals/schema/lobs"),
		require("@s/ui_modals/schema/materials"),
		require("@s/ui_modals/schema/memory_match"),
		Petals,
		require("@s/ui_modals/schema/priority_tokens"),
		require("@s/ui_modals/schema/rbc_materials"),
		require("@s/ui_modals/schema/rbc_upgrades"),
		require("@s/ui_modals/schema/smiley"),
		Discard,
		Stacker,
	},
}
