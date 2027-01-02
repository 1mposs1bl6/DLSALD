const Types = require("@s/types")
const Manager = require("@s/core/manager")
const State = require("@s/state")

const Config = require("@s/core/config")
const StateConfig = Config.State

const Field = require("@s/movement/field")
const FieldNames = Field.FieldNames
const Items = require("@s/listeners/state").Items
const Blooms = Items.Bloom

const FieldAvailable = require("@s/features/field_available")
const PetalFields = require("@s/utils/constants/petal_fields")
const BestField = require("@s/features/best_field")

const Quests = require("@s/features/quests")
const StateQuests = Quests.State
const QuestTasks = StateQuests.Tasks
const QuestNpcs = require("@s/features/quest_npcs")
const QuestMobs = require("@s/features/quest_mobs")
const QuestTool = require("@s/features/quest_tool")

const CHECK_INTERVAL = 1

--time to walk to a bloom and still get something from it
const MIN_BLOOM_TIME = 45

--other tasks can take us away for a while, everything could be different after that
const MAX_STAY = 600

local next_check = 0
local quest_field: string?

const Stay = {
	Chosen = 0,
	LastCheck = 0,
	--- Time we spent in the field
	Time = 0,
	--- If we came for a bloom
	Bloom = false,
}

const function get_color_field(color: string): string?
	return BestField.GetByColor(
		color,
		if color == "Blue"
			then StateConfig.quest_best_blue_field
			elseif color == "Red" then StateConfig.quest_best_red_field
			else StateConfig.quest_best_white_field
	)
end

const function has_petal(bloom: Types.Bloom, petal: string): boolean
	const petals = bloom.Petals
	return petals ~= nil and #petals > 0 and (petal == "Any" or table.find(petals, petal) ~= nil)
end

--- Returns true if there's a bloom in the field which one of the quests needs
const function has_bloom(field: string): boolean
	const now = workspace:GetServerTimeNow()

	for _, quest in StateQuests.List do
		if quest.Type ~= "Petals" or quest.Field and quest.Field ~= field then
			continue
		end

		for _, bloom in Blooms do
			if
				bloom.End > now
				and has_petal(bloom, quest.Color or "Any")
				and (bloom.Field or Field.Find(bloom.Position)) == field
			then
				return true
			end
		end
	end
	return false
end

--- How much each field helps to get this petal
const function get_petal_fields(petal: string): { [string]: number? }
	const fields: { [string]: number? } = {}

	for _, field in PetalFields[petal] or {} do
		fields[field] = 4
	end

	const now = workspace:GetServerTimeNow()
	for _, bloom in Blooms do
		const field = bloom.Field or Field.Find(bloom.Position)
		const time_left = bloom.End - now

		if
			field
			and FieldNames[field]
			and time_left > (if field == quest_field then 0 else MIN_BLOOM_TIME)
			and has_petal(bloom, petal)
		then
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

	--the highest one decides, the other quests only matter if it can be done in more than one field
	local top_bear = 0
	for _, quest in quests do
		top_bear = math.max(top_bear, Quests.GetBearPriority(quest.NPC))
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
			if top_bear > 0 and Quests.GetBearPriority(quest.NPC) == top_bear then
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

--- The list is made again on every refresh. Returns nil if this part of the quest is done
const function find_current(): Types.QuestData?
	const current = StateQuests.Current
	if not current then
		return nil
	end

	for _, list in { StateQuests.List, StateQuests.Priority } do
		for _, quest in list do
			if
				quest.Title == current.Title
				and quest.Type == current.Type
				and quest.Field == current.Field
				and quest.Color == current.Color
			then
				return quest
			end
		end
	end
	return nil
end

--- If the blooms in our field are gone and their petals are picked up
const function is_field_done(): boolean
	const field = quest_field
	if not field or has_bloom(field) then
		return false
	end

	const loot = Items.Field[field]
	return not loot or next(loot.Petal) == nil
end

--- If we should finish what we're doing in this field, blooms appear and disappear all the time
const function should_stay(now: number): boolean
	const field = quest_field
	const quest = find_current()

	if not field or not quest or quest.Type == "Mob" or not FieldAvailable(field) or now - Stay.Chosen > MAX_STAY then
		return false
	end
	StateQuests.Current = quest

	if Field.Find(State.Root.Position) == field then
		Stay.Time += math.min(now - Stay.LastCheck, 5)
	elseif Stay.Time == 0 then
		--keep walking to a bloom, but not if someone else popped it
		return Stay.Bloom and has_bloom(field)
	end

	return Stay.Time < StateConfig.quest_min_stay or not is_field_done()
end

const function choose_field(now: number)
	const staying = should_stay(now)
	Stay.LastCheck = now

	if staying then
		const current = StateQuests.Current
		const duped = Items.CorruptedField ~= nil and not (current and current.Type == "Duped")
		const popped = Stay.Bloom and Stay.Time > 0 and is_field_done()

		if not duped and not popped then
			return
		end

		--the corrupted field doesn't stay for long, and after a bloom we can go to the next one
		const field, quest = get_best_field()
		if not field or not quest or not (duped and quest.Type == "Duped" or popped and has_bloom(field)) then
			return
		end
	end

	const old = quest_field
	quest_field, StateQuests.Current = QuestMobs.GetField(quest_field)
	if not quest_field then
		quest_field, StateQuests.Current = get_best_field()
	end
	if not quest_field then
		quest_field, StateQuests.Current = QuestTool.GetField()
	end

	if quest_field ~= old or not staying then
		Stay.Chosen = now
		Stay.Time = 0
		Stay.Bloom = quest_field ~= nil and has_bloom(quest_field)
	end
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

			if StateConfig.quest_near_blooms then
				const blooms = QuestTasks.Blooms or {}
				blooms[quest.Color or "Any"] = true
				QuestTasks.Blooms = blooms
			end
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
		choose_field(now)
	end

	table.clear(QuestTasks)
	const field = quest_field

	if not context.Passive then
		const quest = StateQuests.Current
		const tool = if field and quest and quest.Type == "Tool" then quest.Tool else nil

		if tool then
			if not QuestTool.Use(tool) then
				--look for something else if it can't be equipped
				next_check = 0
				return context.Cancelled == nil
			end
		elseif QuestTool.IsChanged() then
			if not QuestTool.Restore() then
				return false
			elseif not Quests.IsEnabled() and not QuestTool.IsChanged() then
				Manager.EnabledTasks.quests = nil
			end
		end
	end

	if not field or context.Passive and field ~= State.FieldName then
		return true
	end

	if field ~= State.FieldName then
		Field.Set(field, true, true)
	end
	set_farm_tasks(context, field)

	const quest = StateQuests.Current
	const console = assert(State.Console)
	console.Status(
		true,
		if quest
			then `Quest: {quest.Title} in {field} ({string.gsub(quest.Description, "%.$", "")})`
			else `Quest: ? in {field}`
	)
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

const MobsToggle = require("@s/tasks/main/mobs")

const function refresh()
	Quests.Reset()
	next_check = 0
	quest_field = nil

	const enabled = Quests.IsEnabled()
	--it has to equip your old tool again
	Manager.Cancel("quests", enabled or QuestTool.IsChanged(), State.Task1, "Cancelled", true)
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
		"quest_tools",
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
		MobsToggle()
	end)
end

refresh()
return nil
