const Types = require("@s/types")
const UI = require("@s/ui_schema/builder")
const Rewards = require("@s/utils/constants/planters/rewards").Rewards

const folders: { Types.SchemaFolder } = {}

for _, reward in Rewards do
	const title = `{reward.Name} ({reward.Planter}, every {reward.Days} days)`
	table.insert(
		folders,
		UI.Folder(title, {
			UI.Switch(title, "planters_rewards_" .. reward.ID, false, {
				Tooltip = table.concat(reward.Fields, ", then "),
			}),
		})
	)
end

return UI.Tab("Planter Rewards", "", folders, "planters_rewards_open")
