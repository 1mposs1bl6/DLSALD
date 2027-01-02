--- Mondo Chick spawns on the Mountain Top at every full hour and leaves after 15 minutes
const StateConfig = require("@s/core/config").State
const Manager = require("@s/core/manager")

const Remotes = require("@s/remotes")
const FieldNames = require("@s/movement/field").FieldNames
const Items = require("@s/listeners/state").Items

const RBC = require("@s/features/rbc")
const StickBug = require("@s/features/stickbug")

const FIELD = "Mountain Top Field"

const SPAWN_INTERVAL = 3600
const STAY_TIME = 900

--how long we wait for it after the full hour
const LATE_TIME = 15

const MAX_DEATHS = 3

export type MondoGoal = "Fight" | "Prepare"

--when it appeared, nil if it was there before the script
local spawned_at: number?
local was_gone = false

--hour in which we saw it last
local seen_hour = 0

local ignored: Model?
local deaths = 0
local last_goal: MondoGoal?

const function get_hour(): (number, number)
	const now = workspace:GetServerTimeNow()
	return now // SPAWN_INTERVAL, now % SPAWN_INTERVAL
end

--- Seconds until it leaves, nil if we can't know
const function GetTimeLeft(): number?
	if spawned_at then
		return math.max(0, STAY_TIME - (os.clock() - spawned_at))
	end

	const _, elapsed = get_hour()
	return if elapsed < STAY_TIME then STAY_TIME - elapsed else nil
end

const function should_fight(mondo: Model): boolean
	if mondo == ignored then
		return false
	end

	const time_left = GetTimeLeft()
	const early = if StateConfig.mondo_prep then StateConfig.mondo_prep_time else 0
	return not time_left or time_left <= StateConfig.mondo_time * 60 + early
end

const function should_prepare(): boolean
	--there's no need to be there at the full hour if we wait until it has less health
	if not StateConfig.mondo_prep or StateConfig.mondo_time * 60 < STAY_TIME then
		return false
	end

	const hour, elapsed = get_hour()
	return SPAWN_INTERVAL - elapsed <= StateConfig.mondo_prep_time or elapsed < LATE_TIME and seen_hour ~= hour
end

--- What we should do right now, nil if there's nothing to do
const function GetGoal(): MondoGoal?
	if not StateConfig.mondo or not FieldNames[FIELD] then
		return nil
	end

	const mondo = Items.Mondo
	if not (if mondo then should_fight(mondo) else should_prepare()) then
		return nil
	end

	--it can't be hurt during Robo Bear's Challenge, and Stick Bug is gone before it leaves
	if RBC.GetChallenge(Remotes.Cache()) or StickBug.Find() then
		return nil
	end
	return if mondo then "Fight" else "Prepare"
end

const function Ignore(mondo: Model)
	ignored = mondo
end

--- Returns true if it's time to give up on this one
const function Died(mondo: Model): boolean
	deaths += 1

	if deaths >= MAX_DEATHS then
		Ignore(mondo)
		return true
	end
	return false
end

--- Has to run about once per second. Stops less important tasks as soon as there's something to do
const function Refresh()
	if Items.Mondo then
		seen_hour = get_hour()
		if was_gone then
			was_gone = false
			spawned_at = os.clock()
			deaths = 0
		end
	elseif not was_gone then
		was_gone = true
		ignored = nil
	end

	const goal = GetGoal()
	if goal and goal ~= last_goal then
		Manager.CancelTask1("mondo")
	end
	last_goal = goal
end

return {
	FIELD = FIELD,

	GetTimeLeft = GetTimeLeft,
	GetGoal = GetGoal,
	Ignore = Ignore,
	Died = Died,
	Refresh = Refresh,
}
