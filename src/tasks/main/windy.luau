const Types = require("@s/types")
const Manager = require("@s/core/manager")

const Config = require("@s/core/config")
const StateConfig = Config.State

const State = require("@s/state")
const Context = State.Context

const RunService = require("@s/services").RunService

const Field = require("@s/movement/field")
const WaitUntilLanded = require("@s/movement/walk").WaitUntilLanded

const Farm = require("@s/tasks").Farm
const CollectLoot = require("@s/features/collect_loot")
const Windy = require("@s/features/windy")

--she only starts fighting when someone is close to her
const HIDDEN_RANGE = 10
const FIGHT_RANGE = 30

const LOST_TIME = 10
const HIDDEN_TIME = 60
const LOOT_TIME = 15
const LOOT_WAIT = 4

const function fight(first: Types.WindyTarget)
	const console = assert(State.Console)
	local field = first.Field
	Field.Set(field, true)

	--level we're fighting now, nil if she's hidden
	local fighting: number?
	local status: string?
	local last_seen = os.clock()
	local hidden_since = last_seen

	const options: Types.Context = {
		SkipMask = true,
		SkipMats = true,
		SkipConvert = true,
		SkipSprinklers = true,
		SkipStatus = true,
	}

	while RunService.Heartbeat:Wait() and not Context.Cancelled do
		const target = Windy.Find()

		if fighting and (not target or target.Hidden or target.Level ~= fighting) then
			fighting = nil
			CollectLoot(field, LOOT_TIME, LOOT_WAIT)
			last_seen = os.clock()
			hidden_since = last_seen
			continue
		end

		if not target then
			--she can be between fields or about to come back
			if Windy.LimitReached() or os.clock() - last_seen > LOST_TIME then
				break
			end

			options.Origin = nil
			options.Range = nil
			Farm(options)
			continue
		end

		last_seen = os.clock()
		fighting = if target.Hidden then nil else target.Level

		if target.Field ~= field then
			field = target.Field
			Field.Set(field, true)
			hidden_since = last_seen
		end

		--don't count the time it takes to get to her
		if not target.Hidden or Field.Find(State.Root.Position) ~= field then
			hidden_since = last_seen
		elseif last_seen - hidden_since > HIDDEN_TIME then
			console.Log(`Windy Bee didn't come out in {field}, going back to farming`)
			Windy.Ignore(field)
			break
		end

		const new_status = if target.Hidden
			then `Looking for Windy Bee in {field}`
			else `Fighting lvl {target.Level} Windy Bee in {field}`

		if new_status ~= status then
			status = new_status
			console.Status(true, new_status)
		end

		--her gusts throw us out of the field, there's no path from the air
		if Field.Find(State.Root.Position) ~= field and not WaitUntilLanded(State.Character, State.Humanoid) then
			continue
		end

		options.Origin = target.Pos
		options.Range = if target.Hidden then HIDDEN_RANGE else FIGHT_RANGE
		Farm(options)
	end
end

Manager.Add("windy", function()
	if not Windy.Exists() then
		Manager.EnabledTasks.windy = nil
		return true
	end

	const target = Windy.Find()
	if not target then
		return true
	end

	fight(target)
	return false
end)

const Toggle = require("@s/listeners/events/windy")
Toggle()

Config.OnChange("windy", function()
	Toggle()

	const t1 = State.Task1
	if not StateConfig.windy and t1 and t1.Name == "windy" then
		Context.Cancelled = true
	end
end)

return nil
