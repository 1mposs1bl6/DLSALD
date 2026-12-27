const Types = require("@s/types")
const Manager = require("@s/core/manager")
const State = require("@s/state")

const Config = require("@s/core/config")
const StateConfig = Config.State

const Items = require("@s/listeners/state").Items
const Remotes = require("@s/remotes")
const IsMobReady = Remotes.IsMobReady

const Field = require("@s/movement/field")
const FieldNames = Field.FieldNames
const Movement = require("@s/movement")
const GetPath = require("@s/movement/pathfinding").GetPath

const Quests = require("@s/features/quests")
const StateQuests = Quests.State
const QuestNpcs = require("@s/features/quest_npcs")
const QuestItems = require("@s/features/quest_items")
const Toys = require("@s/features/toys")
const Materials = require("@s/features/materials").Run

const REFRESH_INTERVAL = 1
const TOY_RETRY = 30
const MOB_TIMEOUT = 60
const MOB_RETRY = 180
const MAX_SPAWNER_DISTANCE = 120

const MEMORY_MATCHES = {
	"Memory Match",
	"Mega Memory Match",
	"Winter Memory Match",
	"Night Memory Match",
	"Extreme Memory Match",
}

--bosses need their own logic to survive
const BOSS_SPAWNERS: { [string]: boolean? } = {
	["Commando Chick"] = true,
	["King Beetle Cave"] = true,
	CoconutCrab = true,
	StumpSnail = true,
	TunnelBear = true,
}

--types in StateQuests.Priority that are done by this task
const SUPPORTED: { [string]: boolean? } = {
	Feed = true,
	Items = true,
	Match = true,
	Mob = true,
	Rage = true,
	RJ = true,
	Share = true,
	Toy = true,
}

local next_refresh = 0
local quest_field: string?
local quest_title: string?

const reported: { [string]: boolean? } = {}
const toy_retries: { [string]: number? } = {}

const spawner_fields: { [Instance]: string | false } = {}
const mob_started: { [string]: number? } = {}
const mob_retries: { [string]: number? } = {}

const function report(title: string, description: string)
	const key = `{title}: {description}`
	if not reported[key] then
		reported[key] = true
		const console = assert(State.Console)
		console.Warn("Not automated or switched off -", key)
	end
end

--- Some mobs like Vicious Bee and Cogmowers don't have a spawner to farm at
const function has_spawner(monster_type: string?): boolean
	for _, spawner in workspace.MonsterSpawners:GetChildren() do
		const monster = spawner:FindFirstChild("MonsterType")
		if
			not BOSS_SPAWNERS[spawner.Name]
			and monster
			and monster:IsA("StringValue")
			and monster.Value == monster_type
		then
			return true
		end
	end
	return false
end

--- Lists tasks the player has to do or enable, once each
const function report_manual()
	for _, quest in StateQuests.Manual do
		report(quest.Title, quest.Description)
	end

	for _, quest in StateQuests.Priority do
		if not SUPPORTED[quest.Type] or quest.Type == "Mob" and not has_spawner(quest.MonsterType) then
			report(quest.Title, quest.Description)
		end
	end

	for _, list in { StateQuests.Planters, StateQuests.Puffshrooms } do
		for _, quest in list do
			report(quest.Title, quest.Description)
		end
	end
end

const function is_priority(quest: Types.QuestData): boolean
	return StateConfig.quest_xmas_prio and quest.Theme == "Xmas"
end

const function is_safe(field: string): boolean
	return not (
		field == "Stump Field" and IsMobReady("StumpSnail")
		or field == "Coconut Field" and IsMobReady("CoconutCrab")
		or field == "Mountain Top Field" and Items.Mondo ~= nil
	)
end

const function get_color(field: string): string?
	return if table.find(Field.ListBlue(), field)
		then "Blue"
		elseif table.find(Field.ListRed(), field) then "Red"
		elseif table.find(Field.ListWhite(), field) then "White"
		else nil
end

const function get_color_field(color: string): string?
	local selected: string?
	local fields: { string } = {}

	if color == "Blue" then
		selected = StateConfig.quest_best_blue_field
		fields = Field.ListBlue()
	elseif color == "Red" then
		selected = StateConfig.quest_best_red_field
		fields = Field.ListRed()
	elseif color == "White" then
		selected = StateConfig.quest_best_white_field
		fields = Field.ListWhite()
	else
		return nil
	end

	if selected and FieldNames[selected] and is_safe(selected) then
		return selected
	elseif table.find(fields, StateConfig.field) and is_safe(StateConfig.field) then
		return StateConfig.field
	end

	--sorted by bee requirement so the last ones are the best
	for i = #fields, 1, -1 do
		if is_safe(fields[i]) then
			return fields[i]
		end
	end
	return nil
end

--- Fields which currently have a bloom with this petal
const function get_bloom_fields(petal: string): { [string]: boolean? }
	const fields: { [string]: boolean? } = {}

	for _, bloom in Items.Bloom do
		const field = bloom.Field or Field.Find(bloom.Position)
		const petals = bloom.Petals

		if field and FieldNames[field] and (petal == "Any" or petals and table.find(petals, petal)) then
			fields[field] = true
		end
	end

	return fields
end

--- Picks the field which progresses the most quests at once
const function get_best_field(): (string?, string?)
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
	const blooms: { [Types.QuestData]: { [string]: boolean? } } = {}

	for _, quest in quests do
		const color = quest.Color

		if quest.Field then
			candidates[quest.Field] = true
		elseif quest.Type == "Blooms" then
			const fields = get_bloom_fields(color or "Any")
			blooms[quest] = fields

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

	local best: string?, best_title: string?
	local best_score = 0

	for field in candidates do
		if not FieldNames[field] or not is_safe(field) then
			continue
		end

		const field_color = get_color(field)
		local score = 0
		local top_title: string?
		local top_value = 0

		for _, quest in quests do
			-- stylua: ignore
			local value = if quest.Field then (if quest.Field == field then 8 else 0)
				elseif quest.Type == "Blooms" then (if blooms[quest][field] then 6 else 1)
				elseif quest.Color then (if quest.Color == field_color then 4 else 0)
				else 1

			if is_priority(quest) then
				value *= 100
			end

			score += value
			if value > top_value then
				top_value = value
				top_title = quest.Title
			end
		end

		--staying avoids placing sprinklers again
		if score > 0 and field == quest_field then
			score += 0.5
		end

		if score > best_score then
			best = field
			best_score = score
			best_title = top_title
		end
	end

	return best, best_title
end

const function get_spawner_field(spawner: BasePart): string?
	const cached = spawner_fields[spawner]
	if cached ~= nil then
		return cached or nil
	end

	const territory = spawner:FindFirstChild("Territory")
	const zone = if territory and territory:IsA("ObjectValue") then territory.Value else nil

	if zone and FieldNames[zone.Name] then
		spawner_fields[spawner] = zone.Name
		return zone.Name
	end

	const pos = if zone and zone:IsA("BasePart") then zone.Position else spawner.Position
	local nearest: string? = Field.Find(pos)
	local nearest_distance = MAX_SPAWNER_DISTANCE

	if not nearest then
		for _, field in Field.FieldSearch do
			const center = (field.min + field.max) / 2
			const distance = (Vector3.new(center.X, 0, center.Z) - Vector3.new(pos.X, 0, pos.Z)).Magnitude

			if distance < nearest_distance then
				nearest = field.name
				nearest_distance = distance
			end
		end
	end

	spawner_fields[spawner] = nearest or false
	return nearest
end

--- Returns the field and name of a ready spawner, preferring the field we are already in
const function find_spawner(monster_type: string?): (string?, string?)
	const now = os.clock()
	local best: string?, best_spawner: string?

	for _, spawner in workspace.MonsterSpawners:GetChildren() do
		const name = spawner.Name
		const monster = spawner:FindFirstChild("MonsterType")

		if
			BOSS_SPAWNERS[name]
			or not spawner:IsA("BasePart")
			or not monster
			or not monster:IsA("StringValue")
			or monster.Value ~= monster_type
			or now < (mob_retries[name] or 0)
		then
			continue
		end

		const field = get_spawner_field(spawner)
		if not field or not is_safe(field) or not IsMobReady(name) then
			mob_started[name] = nil
			continue
		end

		if field == quest_field then
			return field, name
		elseif not best then
			best, best_spawner = field, name
		end
	end

	return best, best_spawner
end

--- Mobs spawn and get attacked by bees while farming in their field
const function get_mob_field(): (string?, string?)
	for _, first in { true, false } do
		for _, quest in StateQuests.Priority do
			if quest.Type ~= "Mob" or is_priority(quest) ~= first then
				continue
			end

			const field, spawner = find_spawner(quest.MonsterType)
			if not field or not spawner then
				continue
			end

			--only count the time spent in the field
			if field == Field.Find(State.Root.Position) then
				const now = os.clock()
				const started = mob_started[spawner] or now
				mob_started[spawner] = started

				if now - started > MOB_TIMEOUT then
					mob_started[spawner] = nil
					mob_retries[spawner] = now + MOB_RETRY
					continue
				end
			end

			return field, quest.Title
		end
	end

	return nil, nil
end

--- Returns nil if the toy isn't ready
const function do_toy(name: string, title: string): boolean?
	const now = os.clock()
	if now < (toy_retries[name] or 0) then
		return nil
	end

	const toy = workspace.Toys:FindFirstChild(name)
	const platform = if toy then toy:FindFirstChild("Platform") else nil

	if not toy or not platform or not platform:IsA("BasePart") or name == "Glue Dispenser" then
		return nil
	end

	if Toys.GetCooldown(name, toy, Remotes.Cache()) > 0 then
		return nil
	end

	if not Movement.GummyLeave() then
		return false
	end

	toy_retries[name] = now + TOY_RETRY
	const start_pos = State.Root.Position
	local path: Types.Path?

	if (start_pos - platform.Position).Magnitude > 9 then
		path = GetPath(start_pos, platform.Position, StateConfig.cannon, StateConfig.jump_shortcuts)
		if not path then
			return nil
		end
	end

	const console = assert(State.Console)
	console.Log("Doing", name, "for", title)

	return Toys.DoToy(name, {
		Instance = toy,
		Position = platform.Position,
	}, path)
end

--- Returns nil if there was nothing to do
const function do_action(quest: Types.QuestData): boolean?
	if quest.Type == "Items" or quest.Type == "Share" then
		--only use items in a field so boosts aren't wasted, this doesn't interrupt farming
		if Field.Find(State.Root.Position) then
			const item = if quest.Type == "Share" then "JellyBeans" else quest.Item
			if item then
				QuestItems.UseItem(quest, item)
			end
		end
	elseif quest.Type == "Feed" then
		return QuestItems.Feed(quest)
	elseif quest.Type == "RJ" then
		return QuestItems.RoyalJelly(quest)
	elseif quest.Type == "Toy" then
		return if quest.Toy then do_toy(quest.Toy, quest.Title) else nil
	elseif quest.Type == "Match" then
		for _, name in MEMORY_MATCHES do
			const result = do_toy(name, quest.Title)
			if result ~= nil then
				return result
			end
		end
	end

	return nil
end

const function do_actions(): boolean?
	for _, first in { true, false } do
		for _, quest in StateQuests.Priority do
			if is_priority(quest) == first then
				const result = do_action(quest)
				if result ~= nil then
					return result
				end
			end
		end
	end
	return nil
end

const function use_gumdrops(context: Types.Context, field: string)
	if StateConfig.quest_goo_method ~= "Gumdrops" or Field.Find(State.Root.Position) ~= field then
		return
	end

	const field_color = get_color(field)
	for _, quest in StateQuests.List do
		if
			quest.Type == "Goo"
			and (not quest.Field or quest.Field == field)
			and (not quest.Color or quest.Color == field_color)
		then
			Materials(context, { Skip = true, Gumdrops = true })
			return
		end
	end
end

Manager.Add("quests", function(context)
	--don't leave the field while a passive is active
	if context.Passive then
		return if quest_field and quest_field == State.FieldName then "farm" else true
	end

	const now = os.clock()
	if now >= next_refresh then
		next_refresh = now + REFRESH_INTERVAL
		const job = QuestNpcs.FindJob(Remotes.Cache())

		if job then
			next_refresh = 0
			QuestNpcs.Talk(job)
			return false
		end

		if not StateConfig.quest_enabled and not StateConfig.quest_xmas_all then
			quest_field = nil
			return true
		end

		Quests.Refresh()
		report_manual()

		if do_actions() ~= nil then
			next_refresh = 0
			return false
		end

		quest_field, quest_title = get_mob_field()
		if not quest_field then
			quest_field, quest_title = get_best_field()
		end
	end

	const field = quest_field
	if not field then
		return true
	end

	if field ~= State.FieldName then
		Field.Set(field, true)
	end

	use_gumdrops(context, field)

	const console = assert(State.Console)
	console.Status(true, `Quest: {quest_title or "?"} in {field}`)
	return "farm"
end)

const function refresh()
	const enabled = StateConfig.quest_enabled or StateConfig.quest_xmas_all or next(StateConfig.quest_claim) ~= nil
	next_refresh = 0

	if not enabled then
		quest_field = nil
	end

	Manager.Cancel("quests", enabled, State.Task1, "Cancelled", true)
end

refresh()
Config.OnChange("quest_enabled", refresh)
Config.OnChange("quest_claim", refresh)
Config.OnChange("quest_xmas_all", refresh)

return nil
