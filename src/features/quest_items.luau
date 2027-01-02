const Types = require("@s/types")
const State = require("@s/state")
const Context = State.Context
const StateConfig = require("@s/core/config").State

const Services = require("@s/services")
const Player = Services.LocalPlayer

const Remotes = require("@s/remotes")
const Materials = require("@s/features/materials")
const Movement = require("@s/movement")

export type Cell = {
	X: number,
	Y: number,
	File: Types.BeeFile,
}

const HIVE_X, HIVE_Y = 5, 10
const MAX_JELLIES_PER_VISIT = 10
const RETRY = 120

--commons and rares, same as the "Allowed Bees To RJ" dropdown. A jelly is never used on anything else
const JELLY_BEES: { [string]: boolean? } = {
	BasicBee = true,
	BomberBee = true,
	BraveBee = true,
	BumbleBee = true,
	CoolBee = true,
	HastyBee = true,
	LookerBee = true,
	RadBee = true,
	RascalBee = true,
	StubbornBee = true,
}

--egg type to active name and seconds between uses
const actives: { [string]: { Name: string, Interval: number }? } = {}
for _, material in Materials.List do
	actives[Materials.EggType(material.Name)] = {
		Name = material.Name,
		Interval = material.DefaultInterval * (if material.Seconds then 1 else 60),
	}
end

const retries: { [string]: number? } = {}

const function get_missing(quest: Types.QuestData): number
	const progress = quest.Progress
	return if progress then math.max(0, math.ceil(progress[3] - progress[2])) else 0
end

const function on_cooldown(key: string): boolean
	return os.clock() < (retries[key] or 0)
end

const function get_cells(data: Types.ClientStatCache): { Cell }
	const cells: { Cell } = {}
	const honeycomb = data.Honeycomb

	if honeycomb then
		for x = 1, HIVE_X do
			const column = honeycomb[`x{x}`]
			if not column then
				continue
			end

			for y = 1, HIVE_Y do
				const file = column[`y{y}`]
				if file and file.Type then
					table.insert(cells, { X = x, Y = y, File = file })
				end
			end
		end
	end

	return cells
end

--- Uses an item on the bee and updates the client's copy of the stats like the game does
const function use_on_bee(cell: Cell, item: string, amount: number, data: Types.ClientStatCache): boolean
	const left, ok, honeycomb, discovered, uses =
		Remotes.Event.ConstructHiveCellFromEgg(cell.X, cell.Y, item, amount, false)

	if not ok then
		return false
	end

	const cache: any = data
	cache.Eggs[item] = left
	cache.Honeycomb = honeycomb
	cache.DiscoveredBees = discovered

	if cache.Totals then
		cache.Totals.EggUses = uses
	end
	return true
end

const function move_to_hive(): boolean
	return Movement.Move(Player.SpawnPos.Value.Position, "Hive")
end

--- Doesn't yield, returns true if an item was used
const function UseItem(quest: Types.QuestData, item: string): boolean
	const active = actives[item]
	const data = Remotes.Cache()

	if not active or get_missing(quest) <= 0 or (data.Eggs[item] or 0) <= 0 then
		return false
	end

	const now = workspace:GetServerTimeNow()
	const last = data.PlayerActiveTimes[active.Name]

	if last and now - last < active.Interval then
		return false
	end

	Remotes.Event.PlayerActivesCommand({ Name = active.Name :: any })
	data.PlayerActiveTimes[active.Name] = now

	const console = assert(State.Console)
	console.Log("Using", active.Name, "for", quest.Title)
	return true
end

--- Returns nil if there is nothing to feed, false if it was cancelled
const function Feed(quest: Types.QuestData): boolean?
	const item = quest.Item or "Treat"
	const key = `feed_{item}`

	if on_cooldown(key) then
		return nil
	end

	const amount = math.min(get_missing(quest), Remotes.Cache().Eggs[item] or 0)
	if amount <= 0 then
		return nil
	end

	const console = assert(State.Console)
	console.Status(true, `Feeding {amount} {item}`, `({quest.Title})`)

	if not move_to_hive() then
		return false
	end

	const data = Remotes.Cache()
	local lowest: Cell?

	for _, cell in get_cells(data) do
		if not lowest or cell.File.Lvl < lowest.File.Lvl then
			lowest = cell
		end
	end

	--feeding twice before the quest updates would waste items
	retries[key] = os.clock() + (if lowest and use_on_bee(lowest, item, amount, data) then 5 else RETRY)
	return not Context.Cancelled
end

--- Auto-Jelly makes the server keep rolling, which can use every jelly you have
const function is_auto_jelly_on(data: Types.ClientStatCache): boolean
	for name, value in data.Settings :: any do
		if type(name) == "string" and string.sub(name, 1, 6) == "RollTo" and value and value ~= "" then
			return true
		end
	end
	return false
end

const function is_empty(t: { unknown }?): boolean
	return t == nil or next(t) == nil
end

--- Only bees which are allowed in the config and have nothing to lose
const function find_jelly_bee(data: Types.ClientStatCache): Cell?
	for _, cell in get_cells(data) do
		const file = cell.File
		const bee = `{file.Type}Bee`
		const traits = file.Traits

		--skip the bee if its traits are unknown since it could be gifted
		if
			JELLY_BEES[bee]
			and StateConfig.quest_rj_bee_bl[bee] ~= true
			and traits
			and not table.find(traits, "Gifted")
			and is_empty(file.Mutas)
			and is_empty(file.Equips)
		then
			return cell
		end
	end

	return nil
end

--- Returns nil if there is nothing to use, false if it was cancelled
const function RoyalJelly(quest: Types.QuestData): boolean?
	const key = "jelly"
	if on_cooldown(key) then
		return nil
	end

	const data = Remotes.Cache()
	const console = assert(State.Console)

	if (data.Eggs.RoyalJelly or 0) <= 0 then
		return nil
	end

	if is_auto_jelly_on(data) then
		retries[key] = os.clock() + RETRY
		console.Warn("Turn off Auto-Jelly in the game's settings to use jellies for", quest.Title)
		return nil
	end

	if not find_jelly_bee(data) then
		retries[key] = os.clock() + RETRY
		console.Warn("No allowed bee to use a royal jelly on for", quest.Title)
		return nil
	end

	console.Status(true, "Using royal jelly", `({quest.Title})`)
	if not move_to_hive() then
		return false
	end

	for _ = 1, math.min(get_missing(quest), MAX_JELLIES_PER_VISIT) do
		const cache = Remotes.Cache()
		const cell = if (cache.Eggs.RoyalJelly or 0) > 0 then find_jelly_bee(cache) else nil

		if not cell or not use_on_bee(cell, "RoyalJelly", 1, cache) then
			break
		end

		console.Log(`Used a royal jelly on {cell.File.Type} Bee`)
		task.wait(1)

		if Context.Cancelled then
			return false
		end
	end

	retries[key] = os.clock() + 5
	return true
end

return {
	GetCells = get_cells,
	GetMissing = get_missing,
	MoveToHive = move_to_hive,
	UseOnBee = use_on_bee,

	UseItem = UseItem,
	Feed = Feed,
	RoyalJelly = RoyalJelly,
}
