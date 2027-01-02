const Types = require("@s/types")
const UI = require("@s/ui_schema/builder")
const Amulets = require("@s/utils/constants/amulets")

const tabs: { Types.SchemaTab } = {}

for _, kind in Amulets.List do
	const folders: { Types.SchemaFolder } = {}

	for _, base in kind.Bases do
		const title = if base.Thousands then "Minimum (thousands)" else "Minimum (%)"
		table.insert(
			folders,
			UI.Folder(base.Name, {
				UI.Slider(title, Amulets.BaseID(kind, base), 0, base.Max, 0, { Scale = true }),
			})
		)
	end

	for _, group in kind.Groups do
		const controls: { Types.SchemaItem? } = {}
		const most = math.max(table.unpack(group.Count))

		if most > 1 then
			table.insert(controls, UI.Slider("How Many It Needs", Amulets.CountID(kind, group), 1, most, 1))
		end

		for _, buff in group.Buffs do
			const id = Amulets.BuffID(kind, buff.Name)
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

		--lower tiers don't have all groups
		local lowest = 1
		while group.Count[lowest] == 0 do
			lowest += 1
		end

		const tier = if kind.Tiers and lowest > 1 then kind.Tiers[lowest] else nil
		const last = kind.Tiers and lowest == #kind.Tiers
		table.insert(
			folders,
			UI.Folder(
				if tier then `{group.Name} ({if last then `only {tier}` else `{tier} and better`})` else group.Name,
				controls
			)
		)
	end

	table.insert(tabs, UI.Tab(kind.Title, "", folders))
end

return tabs
