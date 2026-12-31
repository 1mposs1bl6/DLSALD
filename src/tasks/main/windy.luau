const Types = require("@s/types")
const Manager = require("@s/core/manager")

const Config = require("@s/core/config")
const StateConfig = Config.State

const State = require("@s/state")
const Context = State.Context

const Services = require("@s/services")
const RunService = Services.RunService
const WaitWhile = Services.WaitWhile

const Field = require("@s/movement/field")
const Walk = require("@s/movement/walk")
const WaitUntilLanded = Walk.WaitUntilLanded

const Farm = require("@s/tasks").Farm
const CollectLoot = require("@s/features/collect_loot")
const Windy = require("@s/features/windy")
const Flight = require("@s/features/windy_flight").State

--she hides in a cloud, the fight starts when someone jumps into it
const HIDDEN_RANGE = 10
const STAND_RANGE = 3
const AIR_RANGE = 12
const JUMP_TIME = 3
const REACTION_TIME = 1.5

--she's still landing when she's faster
const LAND_SPEED = 8

--distance to the middle of her where we surely touch her
const TOUCH_RANGE = 5
const FIGHT_RANGE = 30

const LOST_TIME = 10
const HIDDEN_TIME = 60
const LOOT_TIME = 15
const LOOT_WAIT = 4
const LOOT_DONE_WAIT = 1.5

const function get_hidden_pos(): Vector3?
	const target = Windy.Find()
	return if target and target.Hidden and not target.Flying then target.Pos else nil
end

--- Stands below her and jumps up. Returns the closest distance to her, nil if we couldn't jump
const function touch(): number?
	const humanoid, root = State.Humanoid, State.Root

	if not WaitUntilLanded(State.Character, humanoid) then
		return nil
	end

	const pos = get_hidden_pos()
	if not pos then
		return nil
	end

	if
		not Walk.WalkTo(humanoid, root, pos, STAND_RANGE)
		and Walk.HorizontalDistanceSquared(root.Position, pos) > AIR_RANGE * AIR_RANGE
	then
		return nil
	end

	local closest = math.huge
	Walk.JumpTo(function()
		const goal = get_hidden_pos()
		if goal then
			closest = math.min(closest, (goal - root.Position).Magnitude)
		end
		return goal
	end, JUMP_TIME)

	if closest <= TOUCH_RANGE then
		WaitWhile(function()
			return not Context.Cancelled and get_hidden_pos() ~= nil
		end, REACTION_TIME)
	end
	return closest
end

const function fight(first: Types.WindyTarget)
	const console = assert(State.Console)
	local field = first.Field
	Field.Set(field, true)

	--level we're fighting now, nil if she's hidden
	local fighting: number?
	local status: string?
	local last_seen = os.clock()
	local hidden_since = last_seen

	local jumps = 0
	local closest = math.huge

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
			CollectLoot(field, LOOT_TIME, LOOT_WAIT, nil, LOOT_DONE_WAIT)
			last_seen = os.clock()
			hidden_since = last_seen
			continue
		end

		if not target then
			--she can be between fields or about to come back
			if Windy.LimitReached() or not Flight.Flying and os.clock() - last_seen > LOST_TIME then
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
		end

		const in_field = Field.Find(State.Root.Position) == field

		--don't count the time it takes to get to her
		if not target.Hidden or target.Flying or not in_field then
			hidden_since = last_seen
			jumps = 0
			closest = math.huge
		elseif last_seen - hidden_since > HIDDEN_TIME then
			console.Log(
				if closest <= TOUCH_RANGE or jumps == 0
					then `Windy Bee didn't come out in {field} after {jumps} jumps, going back to farming`
					else `Couldn't jump up to Windy Bee in {field}, the closest was {math.ceil(closest)} studs away`
			)
			Windy.Ignore(field)
			break
		end

		const new_status = if target.Flying
			then `Windy Bee is flying to {field}, going there`
			elseif target.Hidden and in_field then `Jumping into Windy Bee's cloud in {field}`
			elseif target.Hidden then `Looking for Windy Bee in {field}`
			else `Fighting lvl {target.Level} Windy Bee in {field}`

		if new_status ~= status then
			status = new_status
			console.Status(true, new_status)
		end

		--her gusts throw us out of the field, there's no path from the air
		if not in_field and not WaitUntilLanded(State.Character, State.Humanoid) then
			continue
		end

		if in_field and target.Hidden and not target.Flying and Flight.Speed < LAND_SPEED then
			const distance = touch()
			if distance then
				jumps += 1
				closest = math.min(closest, distance)
				continue
			end
		end

		if target.Flying then
			options.Origin = nil
			options.Range = nil
		else
			options.Origin = target.Pos
			options.Range = if target.Hidden then HIDDEN_RANGE else FIGHT_RANGE
		end

		Windy.Walking.Field = if in_field then nil else field
		Farm(options)
		Windy.Walking.Field = nil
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
