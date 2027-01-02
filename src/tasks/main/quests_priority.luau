const Types = require("@s/types")
const Manager = require("@s/core/manager")
const State = require("@s/state")
const StateConfig = require("@s/core/config").State

const Remotes = require("@s/remotes")
const Movement = require("@s/movement")
const Field = require("@s/movement/field")
const GetPath = require("@s/movement/pathfinding").GetPath

const Quests = require("@s/features/quests")
const StateQuests = Quests.State
const QuestItems = require("@s/features/quest_items")
const QuestMobs = require("@s/features/quest_mobs")
const Runes = require("@s/features/runes")
const AnomalyFields = require("@s/features/anomalies").Fields
const Toys = require("@s/features/toys")
const WindShrine = require("@s/features/wind_shrine")
const CanEquip = require("@s/features/equipment").CanEquip
const Craft = require("@s/features/quest_craft")
const LevelUp = require("@s/features/quest_levels")

const CHECK_INTERVAL = 1
const TOY_RETRY = 30

const MEMORY_MATCHES = {
	"Memory Match",
	"Mega Memory Match",
	"Winter Memory Match",
	"Night Memory Match",
	"Extreme Memory Match",
}

--types in StateQuests.Priority that are done by this task
const SUPPORTED: { [string]: boolean? } = {
	--done by the ant_challenge task
	Ant = true,
	Anomaly = true,
	Craft = true,
	Donate = true,
	Feed = true,
	Items = true,
	Level = true,
	Match = true,
	Mob = true,
	Rage = true,
	RJ = true,
	Rune = true,
	Share = true,
	--done by the quests task
	Tool = true,
	Toy = true,
}

local next_check = 0
const reported: { [string]: boolean? } = {}
const toy_retries: { [string]: number? } = {}

const function report(title: string, description: string)
	const key = `{title}: {description}`
	if not reported[key] then
		reported[key] = true
		const console = assert(State.Console)
		console.Warn("Not automated or switched off -", key)
	end
end

--- Lists tasks the player has to do or enable, once each
const function is_manual(quest: Types.QuestData): boolean
	if quest.Type == "Mob" then
		return not QuestMobs.HasSpawner(quest.MonsterType)
	elseif quest.Type == "Tool" then
		return not quest.Tool or not CanEquip(quest.Tool)
	elseif quest.Type == "Donate" then
		return not quest.Item or not WindShrine.CanQuestDonate(quest.Item)
	end
	return not SUPPORTED[quest.Type]
end

const function report_manual()
	for _, quest in StateQuests.Manual do
		report(quest.Title, quest.Description)
	end

	for _, quest in StateQuests.Priority do
		if is_manual(quest) then
			report(quest.Title, quest.Description)
		end
	end
end

--- Returns nil if the toy isn't ready
const function do_toy(name: string, title: string): boolean?
	const now = os.clock()
	if now < (toy_retries[name] or 0) then
		return nil
	end

	const toy = (if name == "Wind Shrine" then workspace.NPCs else workspace.Toys):FindFirstChild(name)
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

--- Returns nil if it can't be donated now
const function donate(quest: Types.QuestData): boolean?
	const item = quest.Item
	const amount = QuestItems.GetMissing(quest)

	--all at once, because the shrine only takes something every hour
	if not item or State.Bees < 35 or not WindShrine.SetQuestOffer(item, amount) then
		return nil
	end

	const result = do_toy("Wind Shrine", quest.Title)
	WindShrine.SetQuestOffer(nil, 0)
	return result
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
	elseif quest.Type == "Donate" then
		return donate(quest)
	elseif quest.Type == "Craft" then
		return Craft(quest)
	elseif quest.Type == "Level" then
		return LevelUp(quest)
	elseif quest.Type == "RJ" then
		return QuestItems.RoyalJelly(quest)
	elseif quest.Type == "Toy" then
		return if quest.Toy then do_toy(quest.Toy, quest.Title) else nil
	elseif quest.Type == "Rune" then
		return Runes.Activate(quest.Title)
	elseif quest.Type == "Anomaly" then
		--playing it is done by the anomalies task
		const field = if quest.Anomaly then AnomalyFields[quest.Anomaly] else nil
		return if field and StateConfig.quest_runes then Runes.Activate(quest.Title, { [field] = true }) else nil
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
			if (StateConfig.quest_xmas_prio and quest.Theme == "Xmas") == first then
				const result = do_action(quest)
				if result ~= nil then
					return result
				end
			end
		end
	end
	return nil
end

Manager.Add("quests_priority", function()
	const now = os.clock()
	if now < next_check then
		return true
	end
	next_check = now + CHECK_INTERVAL

	Quests.Refresh()
	report_manual()

	if do_actions() ~= nil then
		next_check = 0
		Quests.Reset()
		return false
	end
	return true
end, { "Passive" })

--turned on together with the quests task
return nil
