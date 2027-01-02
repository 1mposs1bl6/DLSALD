const Types = require("@s/types")
const Manager = require("@s/core/manager")
const State = require("@s/state")

const Config = require("@s/core/config")
const StateConfig = Config.State

const Remotes = require("@s/remotes")
const Field = require("@s/movement/field")
const FieldAvailable = require("@s/features/field_available")
const FormatNum = require("@s/utils/format").FormatNum
const Badges = require("@s/features/badges")
const Tasks = require("@s/core/tasks")

const CHECK_INTERVAL = 5

--converting counts as time in the field, but not when other tasks take us away for long
const MAX_STEP = 60

const NO_FIELD = "None"
const CLAIM_INTERVAL = 30

--- This can also be the field to stop at, then other tasks decide where to farm
local chosen: string?
local time_spent = 0
local last_run = 0
local next_check = 0

--- Same amount as on the badge of the field, pollen from challenges doesn't count there
const function get_pollen(field: string, data: Types.ClientStatCache): number
	const totals: any = data.Totals
	const challenge = totals.ChallengePollen
	const all = totals.Pollen.Zones[field] or 0
	return all - (challenge and challenge.Zones and challenge.Zones[field] or 0)
end

const function can_farm(field: string): boolean
	return not StateConfig.badges_bl[field] and FieldAvailable(field)
end

--- Field with the least pollen. Returns the field to stop at if no other field has less
const function get_lowest(data: Types.ClientStatCache): string?
	const stop = StateConfig.badges_low_stop
	local best: string?
	local best_pollen = math.huge

	for field in Field.FieldNames do
		if field ~= stop and can_farm(field) then
			const pollen = get_pollen(field, data)
			if pollen < best_pollen then
				best = field
				best_pollen = pollen
			end
		end
	end

	if stop ~= NO_FIELD and get_pollen(stop, data) <= best_pollen then
		return stop
	end
	return best
end

--- Fields get close to each other after a while, so this stays for some time instead of running around
const function choose_field(data: Types.ClientStatCache)
	const stop = StateConfig.badges_low_stop
	const lowest = get_lowest(data)

	if lowest == chosen then
		return
	elseif chosen and (chosen == stop or can_farm(chosen)) and time_spent < StateConfig.badges_low_stay * 60 then
		return
	end

	chosen = lowest
	time_spent = 0

	if lowest and lowest == stop then
		const console = assert(State.Console)
		console.Log(`{stop} has the least pollen now, so Farm Lowest Pollen Badge stopped. Farming {StateConfig.field}`)
	end
end

local badge_field: string?

--- Farms the badges of fields one after another
const function farm_badges(context: Types.Context): boolean | string
	const now = os.clock()
	const data = Remotes.Cache()

	--don't leave the field while a passive is active
	if not context.Passive and now >= next_check then
		next_check = now + CHECK_INTERVAL

		--the other ones get pollen as well, this finishes one before it starts the next
		const current = badge_field
		const done = not current or not can_farm(current) or not Badges.GetFieldBadge(current, data)
		if done then
			const best = Badges.GetBest(data, can_farm)
			badge_field = if best then best.Field else nil
		end
	end

	const field = badge_field
	const badge = if field then Badges.GetFieldBadge(field, data) else nil
	if not field or not badge or context.Passive and field ~= State.FieldName then
		return true
	end

	if field ~= State.FieldName then
		Field.Set(field, true, true)
	end

	const console = assert(State.Console)
	console.Status(true, `Farming {field} (badge level {badge.Level + 1}: {FormatNum(badge.Needed)} pollen left)`)
	return "farm"
end

Manager.Add("badges", function(context)
	if not StateConfig.badges_low then
		return farm_badges(context)
	end

	const now = os.clock()
	const data = Remotes.Cache()

	time_spent += math.min(now - last_run, MAX_STEP)
	last_run = now

	--don't leave the field while a passive is active
	if not context.Passive and now >= next_check then
		next_check = now + CHECK_INTERVAL
		choose_field(data)
	end

	const field = chosen
	if
		not field
		or field == StateConfig.badges_low_stop
		or context.Passive and field ~= State.FieldName
	then
		return true
	end

	if field ~= State.FieldName then
		Field.Set(field, true, true)
	end

	const console = assert(State.Console)
	console.Status(true, `Farming {field} (least pollen: {FormatNum(get_pollen(field, data))})`)
	return "farm"
end)

const function refresh()
	chosen = nil
	badge_field = nil
	time_spent = 0
	next_check = 0
	Manager.Cancel("badges", StateConfig.badges_low or StateConfig.badges, State.Task1, "Cancelled", true)
end

for _, name in { "badges_low", "badges_low_stop", "badges_bl", "badges", "badges_prio" } do
	Config.OnChange(name, refresh)
end

--- Claims what's done, also while something else is farmed
const function refresh_claim()
	if not StateConfig.badges_claim then
		Tasks.Cancel("badges_claim")
		return
	end

	Tasks.Add("badges_claim", function()
		while true do
			if State.Active then
				Badges.CollectAll()
			end
			task.wait(CLAIM_INTERVAL)
		end
	end)
end

refresh()
refresh_claim()
Config.OnChange("badges_claim", refresh_claim)
return nil
