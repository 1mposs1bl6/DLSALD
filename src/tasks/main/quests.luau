const Types = require("@s/types")
const Manager = require("@s/core/manager")
const State = require("@s/state")

const Config = require("@s/core/config")
const StateConfig = Config.State

const Field = require("@s/movement/field")
const FieldNames = Field.FieldNames
const Blooms = require("@s/listeners/state").Items.Bloom

const FieldAvailable = require("@s/features/field_available")
const PetalFields = require("@s/utils/constants/petal_fields")
const BestField = require("@s/features/best_field")

const Quests = require("@s/features/quests")
const StateQuests = Quests.State
const QuestTasks = StateQuests.Tasks
const QuestNpcs = require("@s/features/quest_npcs")
const QuestMobs = require("@s/features/quest_mobs")

const CHECK_INTERVAL = 1

local next_check = 0
local quest_field: string?

const function get_color_field(color: string): string?
	return BestField.GetByColor(
		color,
		if color == "Blue"
			then StateConfig.quest_best_blue_field
			elseif color == "Red" then StateConfig.quest_best_red_field
			else StateConfig.quest_best_white_field
	)
end

--- How much each field helps to get this petal
const function get_petal_fields(petal: string): { [string]: number? }
	const fields: { [string]: number? } = {}

	for _, field in PetalFields[petal] or {} do
		fields[field] = 4
	end

	for _, bloom in Blooms do
		const field = bloom.Field or Field.Find(bloom.Position)
		const petals = bloom.Petals

		if field and FieldNames[field] and (petal == "Any" or petals and table.find(petals, petal)) then
			fields[field] = 6
		end
	end

	return fields
end

--- Picks the field which progresses the most quests at once
const function get_best_field(): (string?, Types.QuestData?)
	const quests: { Types.QuestData } = table.clone(StateQuests.List)
	for _, quest in StateQuests.Priority do
		if quest.Type == "Rage" then
			table.insert(quests, quest)
		end
	end

	if #quests == 0 then
		return nil, nil
	end

	const candidates: { [string]: boolean? } = { [StateConfig.field] = true }
	const petals: { [Types.QuestData]: { [string]: number? } } = {}

	for _, quest in quests do
		const color = quest.Color

		if quest.Field then
			candidates[quest.Field] = true
		elseif quest.Type == "Petals" then
			const fields = get_petal_fields(color or "Any")
			petals[quest] = fields

			for field in fields do
				candidates[field] = true
			end
		elseif color then
			const field = get_color_field(color)
			if field then
				candidates[field] = true
			end
		end
	end

	local best: string?, best_quest: Types.QuestData?
	local best_score = 0

	for field in candidates do
		if not FieldAvailable(field) then
			continue
		end

		const field_color = BestField.GetColor(field)
		local score = 0
		local top_quest: Types.QuestData?
		local top_value = 0

		for _, quest in quests do
			-- stylua: ignore
			local value = if quest.Field then (if quest.Field ~= field then 0
					--the corrupted field doesn't stay for long
					elseif quest.Type == "Duped" then 20
					else 8)
				elseif quest.Type == "Petals" then petals[quest][field] or 1
				elseif quest.Color then (if quest.Color == field_color then 4 else 0)
				else 1

			if StateConfig.quest_xmas_prio and quest.Theme == "Xmas" then
				value *= 100
			end

			score += value
			if value > top_value then
				top_value = value
				top_quest = quest
			end
		end

		--staying avoids placing sprinklers again
		if score > 0 and field == quest_field then
			score += 0.5
		end

		if score > best_score then
			best = field
			best_score = score
			best_quest = top_quest
		end
	end

	return best, best_quest
end

--- Turns on what the quests need while farming in this field
const function set_farm_tasks(context: Types.Context, field: string)
	const color = BestField.GetColor(field)

	for _, quest in StateQuests.List do
		if quest.Field and quest.Field ~= field then
			continue
		end

		if quest.Type == "Duped" then
			QuestTasks.DupedTokens = true
		elseif quest.Type == "Petals" then
			QuestTasks.Petals = true
			QuestTasks.Blooms = StateConfig.quest_near_blooms or nil
		elseif
			quest.Type == "Goo"
			and StateConfig.quest_goo_method == "Gumdrops"
			and (not quest.Color or quest.Color == color)
		then
			context.Gumdrops = true
			Manager.EnabledTasks.materials = true
		end
	end
end

Manager.Add("quests", function(context)
	const now = os.clock()

	--don't leave the field while a passive is active
	if not context.Passive and now >= next_check then
		next_check = now + CHECK_INTERVAL
		Quests.Refresh()

		quest_field, StateQuests.Current = QuestMobs.GetField(quest_field)
		if not quest_field then
			quest_field, StateQuests.Current = get_best_field()
		end
	end

	table.clear(QuestTasks)
	const field = quest_field

	if not field or context.Passive and field ~= State.FieldName then
		return true
	end

	if field ~= State.FieldName then
		Field.Set(field, true, true)
	end
	set_farm_tasks(context, field)

	const quest = StateQuests.Current
	const console = assert(State.Console)
	console.Status(true, `Quest: {if quest then quest.Title else "?"} in {field}`)
	return "farm"
end)

const FlowersToggle = require("@s/listeners/events/flowers")
Config.OnChange("quest_ants", FlowersToggle)
FlowersToggle()

const BloomsToggle = require("@s/listeners/hooks/blooms")
const PuffshroomsToggle = require("@s/listeners/events/puffshrooms")
const AnomaliesToggle = require("@s/listeners/events/anomalies")
Config.OnChange("quest_puffs", PuffshroomsToggle)
PuffshroomsToggle()

const function refresh()
	Quests.Reset()
	next_check = 0
	quest_field = nil

	const enabled = Quests.IsEnabled()
	Manager.Cancel("quests", enabled, State.Task1, "Cancelled", true)
	Manager.Cancel("quests_priority", enabled, State.Task1, "Cancelled", true)
	Manager.Cancel("claim_quests", QuestNpcs.IsEnabled(), State.Task1, "Cancelled", true)
	AnomaliesToggle()
end

for _, name in
	{
		"quest_best_blue_field",
		"quest_best_red_field",
		"quest_best_white_field",
		"quest_goo_method",
		"quest_xmas",
		"quest_xmas_pick",
		"quest_xmas_prio",
		"quest_presents",
		"quest_pollen",
		"quest_goo",
		"quest_passive",
		"quest_petals",
		"quest_lobs",
		"quest_runes",
		"quest_anomalies",
	}
do
	Config.OnChange(name, refresh)
end

--only one function can listen to a switch, so these also update what else depends on them
Config.OnChange("quest_near_blooms", function()
	BloomsToggle()
	refresh()
end)
BloomsToggle()

for _, name in { "quest_enabled", "quest_xmas_all" } do
	Config.OnChange(name, function()
		refresh()
		PuffshroomsToggle()
	end)
end

refresh()
return nil
