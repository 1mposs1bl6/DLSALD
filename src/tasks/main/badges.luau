const Types = require("@s/types")
const Manager = require("@s/core/manager")
const State = require("@s/state")

const Config = require("@s/core/config")
const StateConfig = Config.State

const Remotes = require("@s/remotes")
const Field = require("@s/movement/field")
const FieldAvailable = require("@s/features/field_available")
const FormatNum = require("@s/utils/format").FormatNum

const CHECK_INTERVAL = 5

--converting counts as time in the field, but not when other tasks take us away for long
const MAX_STEP = 60

const NO_FIELD = "None"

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

Manager.Add("badges", function(context)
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
	time_spent = 0
	next_check = 0
	Manager.Cancel("badges", StateConfig.badges_low, State.Task1, "Cancelled", true)
end

for _, name in { "badges_low", "badges_low_stop", "badges_bl" } do
	Config.OnChange(name, refresh)
end

refresh()
return nil
