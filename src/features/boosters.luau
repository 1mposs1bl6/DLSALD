--- Uses field boosters, dice and Glitter
const Types = require("@s/types")
const State = require("@s/state")
const Context = State.Context
const StateConfig = require("@s/core/config").State

const Remotes = require("@s/remotes")
const Toys = require("@s/features/toys")
const FieldBoost = require("@s/features/field_boost")

const Movement = require("@s/movement")
const Field = require("@s/movement/field")
const GetPath = require("@s/movement/pathfinding").GetPath

const TOYS = { "Blue Field Booster", "Red Field Booster", "Field Booster" }
--the weakest ones first
const DICE = { { "Field Dice", "FieldDice" }, { "Smooth Dice", "SmoothDice" }, { "Loaded Dice", "LoadedDice" } }

const GLITTER_COOLDOWN = 906
const ROLL_INTERVAL = 3
const TOY_RETRY = 120
const MAX_TOY_WAIT = 60

local next_roll = 0
local next_toys = 0
const retry_at: { [string]: number? } = {}

--- Presses the next booster which is ready. Returns nil if there's none, false if it didn't work
const function UseToys(): boolean?
	const now = os.clock()
	if now < next_toys then
		return nil
	end

	const data = Remotes.Cache()
	local wait_time = MAX_TOY_WAIT

	for _, name in TOYS do
		if not StateConfig.boosters_allowed[name] then
			continue
		end

		const toy = workspace.Toys:FindFirstChild(name)
		const platform = if toy then toy:FindFirstChild("Platform") else nil
		if not toy or not platform or not platform:IsA("BasePart") then
			continue
		end

		const cooldown = math.max(Toys.GetCooldown(name, toy, data), (retry_at[name] or 0) - now)
		if cooldown > 0 then
			wait_time = math.min(wait_time, cooldown)
			continue
		end

		if not Movement.GummyLeave() then
			return false
		end

		const pos = State.Root.Position
		const near = (pos - platform.Position).Magnitude <= 9
		const path = if near
			then nil
			else GetPath(pos, platform.Position, StateConfig.cannon, StateConfig.jump_shortcuts)

		if not near and not path then
			retry_at[name] = now + TOY_RETRY
			continue
		end

		const done = Toys.DoToy(name, { Instance = toy, Position = platform.Position }, path)
		if not Context.Cancelled then
			--the game needs a moment until its cooldown is counted
			retry_at[name] = os.clock() + (if done then 10 else TOY_RETRY)
		end
		return done
	end

	next_toys = now + wait_time
	return nil
end

const function use(name: string, reason: string, data: Types.ClientStatCache)
	const console = assert(State.Console)
	console.Log(`Using {name} ({reason})`)

	Remotes.Event.PlayerActivesCommand({ Name = name })
	data.PlayerActiveTimes[name] = workspace:GetServerTimeNow()
	next_roll = os.clock() + ROLL_INTERVAL
end

--- Uses dice and Glitter until a field has the boost we want. Has to be called while farming.
--- `target`: the only field which counts, instead of the one with the best boost
const function UseItems(wanted: number, target: string?)
	if os.clock() < next_roll then
		return
	end

	const here = Field.Find(State.Root.Position)
	const allowed = StateConfig.boosters_allowed
	if not here or not (allowed.Glitter or allowed["Field Dice"] or allowed["Smooth Dice"] or allowed["Loaded Dice"]) then
		return
	end

	local field, level, time_left = target or StateConfig.field, 0, 0
	if target then
		level, time_left = FieldBoost.Get(target)
	else
		const best = FieldBoost.GetBest(1)
		if best then
			field, level, time_left = best.Field, best.Level, best.TimeLeft
		end
	end

	if level >= wanted or level == 0 and StateConfig.boosters_required then
		return
	end

	const data = Remotes.Cache()
	const reason = `{field} has x{level}, wanted x{wanted}`

	if allowed.Glitter and here == field and (data.Eggs.Glitter or 0) > 0 then
		const last = data.PlayerActiveTimes.Glitter
		if not last or workspace:GetServerTimeNow() - last > GLITTER_COOLDOWN then
			use("Glitter", reason, data)
			return
		end
	end

	--it would run out before the dice hit it again
	if level > 0 and time_left < StateConfig.boosters_dice_time then
		return
	end

	for _, dice in DICE do
		if allowed[dice[1]] and ((data.Eggs :: any)[dice[2]] or 0) > 0 then
			use(dice[1], reason, data)
			return
		end
	end
end

const function Reset()
	next_toys = 0
	table.clear(retry_at)
end

return {
	UseToys = UseToys,
	UseItems = UseItems,
	Reset = Reset,
}
