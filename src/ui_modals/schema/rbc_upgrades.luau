const Types = require("@s/types")
const UI = require("@s/ui_schema/builder")
const Upgrades = require("@s/utils/constants/rbc_upgrades")

const folders: { Types.SchemaFolder } = {}

for _, upgrade in Upgrades.List do
	const name = upgrade.Name
	const prefix = Upgrades.ConfigPrefix(name)

	const controls: { Types.SchemaItem? } = {
		UI.Switch(name, prefix, false),
		UI.Switch("Buy First", prefix .. "_prio", false, { Indent = true }),
	}

	if upgrade.Max > 1 then
		table.insert(
			controls,
			UI.Slider("Stop At Level", prefix .. "_max", 1, upgrade.Max, upgrade.Max, { Scale = true, Indent = true })
		)
	end

	table.insert(
		controls,
		UI.Dropdown("Skip In Rounds", prefix .. "_bl", Upgrades.Rounds, nil, { Multiple = true, Indent = true })
	)
	table.insert(folders, UI.Folder(name, controls))
end

return UI.Tab("RBC Upgrades", "", folders)
