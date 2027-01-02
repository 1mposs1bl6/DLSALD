--- What the tasks of King Beetle, Tunnel Bear and Coconut Crab have in common
const Manager = require("@s/core/manager")
const Tasks = require("@s/core/tasks")
const Config = require("@s/core/config")
const Values = Config.Values

const State = require("@s/state")
const Context = State.Context
const WaitWhile = require("@s/services").WaitWhile

const Items = require("@s/listeners/state").Items
const Remotes = require("@s/remotes")
const Movement = require("@s/movement")
const GetPath = require("@s/movement/pathfinding").GetPath
const WaitUntilLanded = require("@s/movement/walk").WaitUntilLanded

const Bosses = require("@s/features/bosses")
type BossInfo = typeof(Bosses.CRAB)

const SPAWN_TIME = 12
const NO_PATH_TIME = 120
const NO_SPAWN_TIME = 300
--it left because we were too slow
const LONG_FIGHT = 100
--until the game tells us that it was a kill
const KILL_TIME = 4

type BossActions = {
	--- Returns true once we're where it appears
	read Travel: () -> boolean,
	--- Returns true if it's gone
	read Fight: (Model) -> boolean,
	read Loot: () -> (),
	--- It left or never came
	read GotAway: (() -> ())?,
}

local status: string?

const function SetStatus(text: string)
	if text ~= status then
		status = text
		const console = assert(State.Console)
		console.Status(true, text)
	end
end

--- Walks somewhere outside of the fields. Waits before trying again if there's no way
const function GoTo(boss: BossInfo, pos: Vector3): boolean
	if not Movement.GummyLeave() or not WaitUntilLanded(State.Character, State.Humanoid) then
		return false
	end

	const from = State.Root.Position
	if (from - pos).Magnitude <= 9 then
		return true
	end

	--pathfinding without a route would reset the character
	const path = GetPath(from, pos, Values.cannon == true, Values.jump_shortcuts == true)
	if not path then
		const console = assert(State.Console)
		console.Warn(`There's no way to {boss.Name} from here, trying again in 2 minutes`)
		Bosses.Ignore(boss, NO_PATH_TIME)
		return false
	end

	SetStatus(`Going to {boss.Name}`)
	return Movement.Move(pos, boss.Name, path, true)
end

const function TooStrong(boss: BossInfo)
	const console = assert(State.Console)
	console.Warn(`Your bees are too slow against {boss.Name}, trying again in 30 minutes`)
	Bosses.Ignore(boss, Bosses.GIVE_UP_TIME)
end

--- Returns true if we died, it can also happen on the way
const function check_death(boss: BossInfo): boolean
	if State.Humanoid.Health > 0 then
		return false
	end

	if Bosses.Died(boss) then
		const console = assert(State.Console)
		console.Warn(`Defeated too often by {boss.Name}, trying again in 30 minutes`)
	end
	return true
end

const function run(boss: BossInfo, actions: BossActions)
	const console = assert(State.Console)
	status = nil

	if not actions.Travel() then
		check_death(boss)
		return
	end

	if not Items[boss.Key] then
		SetStatus(`Waiting for {boss.Name}`)
		const appeared = WaitWhile(function()
			return not Context.Cancelled and State.Humanoid.Health > 0 and not Items[boss.Key]
		end, SPAWN_TIME)

		if Context.Cancelled or check_death(boss) then
			return
		elseif not appeared or not Items[boss.Key] then
			console.Warn(`{boss.Name} didn't appear, trying again in 5 minutes`)
			Bosses.Ignore(boss, NO_SPAWN_TIME)
			if actions.GotAway then
				actions.GotAway()
			end
			return
		end
	end

	const monster = assert(Items[boss.Key])
	const start = os.clock()
	const gone = actions.Fight(monster)

	if not check_death(boss) and gone then
		const killed = WaitWhile(function()
			return not Context.Cancelled and Remotes.IsMobReady(boss.Spawner)
		end, KILL_TIME)

		if Context.Cancelled then
			return
		elseif killed then
			console.Log(`{boss.Name} defeated after {math.ceil(os.clock() - start)} seconds`)
			Bosses.Defeated(boss)
			SetStatus(`Collecting loot from {boss.Name}`)
			actions.Loot()
		else
			console.Log(`{boss.Name} got away`)
			const weak = os.clock() - start > LONG_FIGHT
			Bosses.Ignore(boss, if weak then Bosses.GIVE_UP_TIME else NO_PATH_TIME)
			if actions.GotAway then
				actions.GotAway()
			end
		end
	end
end

const function Add(boss: BossInfo, actions: BossActions)
	const name = boss.Task

	Manager.Add(name, function()
		if not Bosses.IsGoal(boss) then
			return true
		end
		run(boss, actions)
		return false
	end)

	const function refresh()
		Bosses.Retry(boss)
		Manager.Cancel(name, Values[name] == true, State.Task1, "Cancelled", true)
	end

	refresh()
	Config.OnChange(name, refresh)
end

--notices when one of them is ready again
Tasks.Add("bosses", function()
	while true do
		Bosses.Refresh()
		task.wait(1)
	end
end)

return {
	Add = Add,
	GoTo = GoTo,
	SetStatus = SetStatus,
	TooStrong = TooStrong,
}
