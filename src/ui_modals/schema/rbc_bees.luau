const Types = require("@s/types")
const UI = require("@s/ui_schema/builder")
const Bees = require("@s/utils/constants/bees")

const folders: { Types.SchemaItem } = {}

for _, name in Bees do
	const id = `rbc_bee_{string.lower(name)}`
	table.insert(
		folders,
		UI.Folder(`{name} Bee`, {
			UI.Switch(`{name} Bee`, id, false),
			UI.Slider("Priority", id .. "_prio", 1, 10, 5, { Indent = true }),
		})
	)
end

return UI.Tab("Configure Bee Priority", "", folders)
