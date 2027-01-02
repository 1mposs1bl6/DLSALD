const Types = require("@s/types")
const UI = require("@s/ui_schema/builder")
const Bears = require("@s/utils/constants/bear_priority")

const folders: { Types.SchemaFolder } = {}

for _, bear in Bears do
	const id = `quest_bear_prio_{bear.ID}`
	table.insert(
		folders,
		UI.Folder(bear.Name, {
			UI.Switch(bear.Name, id, false),
			UI.Slider("Priority", id .. "_level", 1, 10, 5, { Indent = true }),
		})
	)
end

return UI.Tab("Configure Bear Priority", "", folders)
