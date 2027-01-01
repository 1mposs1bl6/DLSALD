const Types = require("@s/types")
const UI = require("@s/ui_schema/builder")
const Materials = require("@s/features/materials")
const Rounds = require("@s/utils/constants/rbc_upgrades").Rounds

const folders: { Types.SchemaFolder } = {}

for _, material in Materials.List do
	const name = material.Name
	const prefix = "rbc_" .. Materials.ConfigPrefix(name)
	const unit = if material.Seconds then "secs" else "mins"

	const controls: { Types.SchemaItem? } = {
		UI.Switch(name, prefix, false),
		UI.Slider(`Interval ({unit})`, prefix .. "_interval", material.Seconds or 1, 60, material.DefaultInterval, {
			Scale = true,
			Indent = true,
		}),
		UI.Dropdown("Skip In Rounds", prefix .. "_bl", Rounds, nil, { Multiple = true, Indent = true }),
	}

	table.insert(folders, UI.Folder(name, controls))
end

return UI.Tab("RBC Materials", "", folders)
