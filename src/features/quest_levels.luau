const Types = require("@s/types")
const State = require("@s/state")
const Context = State.Context
const StateConfig = require("@s/core/config").State

const Remotes = require("@s/remotes")
const Player = require("@s/services").LocalPlayer
const Movement = require("@s/movement")
const TreatShop = require("@s/movement/shops").TreatShop
const QuestItems = require("@s/features/quest_items")
const FormatNum = require("@s/utils/format").FormatNum

const TREAT_PRICE = 10000
const BOND_PER_TREAT = 10

--not worth a trip to the hive for fewer treats, unless they're enough
const MIN_TREATS = 100
--the first ones show how much bond a treat really gives
const FIRST_TREATS = 10
const RETRY = 120

--total bond for each level
const LEVEL_BOND = {
	0,
	10,
	50,
	250,
	1000,
	5000,
	20000,
	80000,
	350000,
	800000,
	2000000,
	4000000,
	8000000,
	15000000,
	30000000,
}

local retry_at = 0
--- Honey spent on treats since the script started
local spent = 0
local warned: string?

const function warn_once(message: string)
	if warned ~= message then
		warned = message
		const console = assert(State.Console)
		console.Warn(message)
	end
end

const function get_bond(file: Types.BeeFile): number
	return math.max(file.Bond or 0, LEVEL_BOND[file.Lvl] or 0)
end

--- The bee which needs the least to reach the level
const function find_bee(data: Types.ClientStatCache, level: number): (QuestItems.Cell?, number)
	const target = LEVEL_BOND[level]
	local best: QuestItems.Cell?
	local best_bond = math.huge

	if target then
		for _, cell in QuestItems.GetCells(data) do
			if cell.File.Lvl < level then
				const bond = target - get_bond(cell.File)
				if bond > 0 and bond < best_bond then
					best = cell
					best_bond = bond
				end
			end
		end
	end

	return best, best_bond
end

--- How many treats we can buy without spending more than the setting allows
const function get_affordable(): number
	const honey = Player.CoreStats.Honey.Value
	const budget = (honey + spent) * StateConfig.quest_treats_max / 100 - spent
	return math.max(0, math.floor(math.min(honey, budget) / TREAT_PRICE))
end

--- Returns false if it was cancelled or didn't work
const function buy_treats(amount: number, title: string): boolean
	const console = assert(State.Console)
	console.Status(true, `Buying {FormatNum(amount)} treats for {FormatNum(amount * TREAT_PRICE)} honey`, `({title})`)

	if not Movement.Move(TreatShop, "Treat Shop") then
		return false
	end

	if not Remotes.Event.ItemPackageEvent("Purchase", { Category = "Eggs", Type = "Treat", Amount = amount }) then
		console.Warn("Couldn't buy treats")
		retry_at = os.clock() + RETRY
		return false
	end

	spent += amount * TREAT_PRICE
	console.Log(`Bought {FormatNum(amount)} treats for {title}`)
	task.wait(0.5)
	return not Context.Cancelled
end

--- Returns false if it didn't work
const function feed(cell: QuestItems.Cell, bond: number): boolean
	local treats = Remotes.Cache().Eggs.Treat or 0
	const first = math.min(FIRST_TREATS, treats, math.ceil(bond / BOND_PER_TREAT))

	if first <= 0 or not QuestItems.UseOnBee(cell, "Treat", first, Remotes.Cache()) then
		return false
	end

	const before = get_bond(cell.File)
	local now = before
	for _, v in QuestItems.GetCells(Remotes.Cache()) do
		if v.X == cell.X and v.Y == cell.Y then
			now = get_bond(v.File)
		end
	end

	const per_treat = math.max((now - before) / first, BOND_PER_TREAT)
	treats = Remotes.Cache().Eggs.Treat or 0
	const rest = math.min(treats, math.ceil((bond - per_treat * first) / per_treat))

	task.wait(0.3)
	return rest <= 0 or QuestItems.UseOnBee(cell, "Treat", rest, Remotes.Cache())
end

--- Feeds treats to the bees which are closest to the level. Returns nil if there's nothing to do, false if it was cancelled
return function(quest: Types.QuestData): boolean?
	const level = quest.Level
	local missing = QuestItems.GetMissing(quest)

	if not level or missing <= 0 or os.clock() < retry_at then
		return nil
	end

	const data = Remotes.Cache()
	const cell, bond = find_bee(data, level)
	if not cell then
		return nil
	end

	const needed = math.ceil(bond / BOND_PER_TREAT)
	const owned = data.Eggs.Treat or 0

	if owned < math.min(needed, MIN_TREATS) then
		const amount = if StateConfig.quest_treats then math.min(needed - owned, get_affordable()) else 0

		if owned + amount < math.min(needed, MIN_TREATS) then
			retry_at = os.clock() + RETRY
			warn_once(
				`{quest.Title} needs {FormatNum(needed - owned)} more treats for the next bee to reach level {level}`
			)
			return nil
		end

		if not buy_treats(amount, quest.Title) then
			return false
		end
	end

	const console = assert(State.Console)
	console.Status(true, `Leveling up bees to {level}`, `({quest.Title})`)

	if not QuestItems.MoveToHive() then
		return false
	end

	while missing > 0 and not Context.Cancelled do
		const bee, bee_bond = find_bee(Remotes.Cache(), level)
		if not bee or (Remotes.Cache().Eggs.Treat or 0) <= 0 then
			break
		end

		if not feed(bee, bee_bond) then
			retry_at = os.clock() + RETRY
			break
		end

		task.wait(0.3)
		const next_bee, next_bond = find_bee(Remotes.Cache(), level)
		if next_bee and next_bee.X == bee.X and next_bee.Y == bee.Y and next_bond < math.huge then
			--not enough treats for this one
			break
		end

		missing -= 1
		console.Log(`{bee.File.Type} Bee reached level {level}`)
	end

	retry_at = math.max(retry_at, os.clock() + 5)
	return not Context.Cancelled
end
