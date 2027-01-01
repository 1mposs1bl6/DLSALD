const Types = require("@s/types")
const UI = require("@s/ui_schema/builder")
const CogAmulet = require("@s/utils/constants/cog_amulet")

const folders: { Types.SchemaFolder } = {
	UI.Folder("Capacity", {
		UI.Slider("Minimum (thousands)", CogAmulet.CAPACITY_ID, 0, 250, 0, { Scale = true }),
	}),
}

for _, group in CogAmulet.GROUPS do
	const controls: { Types.SchemaItem? } = {}

	for _, buff in group.Buffs do
		const id = CogAmulet.ConfigPrefix(buff.Name)
		table.insert(controls, UI.Switch(buff.Name, id, false))

		if buff.Min ~= buff.Max then
			const title = if buff.Flat then "Minimum" else "Minimum (%)"
			table.insert(controls, UI.Slider(title, id .. "_min", buff.Min, buff.Max, buff.Min, {
				Scale = true,
				Indent = true,
				ShowIf = { Id = id },
			}))
		end
	end

	table.insert(folders, UI.Folder(if group.MinTier then `{group.Name} (Diamond and Supreme)` else group.Name, controls))
end

return UI.Tab("Cog Amulet", "", folders)
