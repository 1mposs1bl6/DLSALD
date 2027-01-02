const Types = require("@s/types")
const UI = require("@s/ui_schema/builder")
const Beequips = require("@s/utils/constants/beequips")

const function create(
	title: string,
	names: { string },
	prefix: string,
	slider_title: string,
	slider_id: string,
	default: number
): Types.SchemaTab
	const folders: { Types.SchemaFolder } = {}

	for _, name in names do
		const id = prefix .. Beequips.Key(name)
		const title2 = Beequips.DisplayNames[name] or name

		table.insert(
			folders,
			UI.Folder(title2, {
				UI.Switch(title2, id, false),
				UI.Slider(slider_title, id .. slider_id, 0, 5, default, { Scale = true, Indent = true }),
			})
		)
	end
	return UI.Tab(title, "", folders)
end

return {
	create("Beequips To Buy", Beequips.Shop, "bqs_buy_", "Min Potential (stars)", "_min", 4),
	create("Beequips To Delete", Beequips.All, "bqs_del_", "Delete Below (stars)", "_max", 3),
}
