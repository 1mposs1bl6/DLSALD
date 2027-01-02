--- When to go to the bosses which are only there for us, and when to give up on them
const StateConfig = require("@s/core/config").State
const Values = require("@s/core/config").Values
const Manager = require("@s/core/manager")

const State = require("@s/state")
const Items = require("@s/listeners/state").Items

const Remotes = require("@s/remotes")
const FieldNames = require("@s/movement/field").FieldNames

const RBC = require("@s/features/rbc")
const StickBug = require("@s/features/stickbug")

const MAX_DEATHS = 3
const GIVE_UP_TIME = 1800

--the game needs a moment until it counts a kill
const DEFEATED_TIME = 20

--it can take long until there's a token, the boss shouldn't wait forever
const MAX_LOVE_WAIT = 300

export type BossTask = "crab" | "tunnel_bear" | "king_beetle"

type BossInfo = {
	read Task: BossTask,
	read Name: string,
	--- In the state of the monster listener
	read Key: "CocoCrab" | "TunnelBear" | "KingBeetle",
	--- In workspace.MonsterSpawners
	read Spawner: string,
	read Bees: number,
	read Field: string?,
}

const CRAB: BossInfo = {
	Task = "crab",
	Name = "Coconut Crab",
	Key = "CocoCrab",
	Spawner = "CoconutCrab",
	Bees = 35,
	Field = "Coconut Field",
}

const TUNNEL_BEAR: BossInfo = {
	Task = "tunnel_bear",
	Name = "Tunnel Bear",
	Key = "TunnelBear",
	Spawner = "TunnelBear",
	Bees = 10,
}

const KING_BEETLE: BossInfo = {
	Task = "king_beetle",
	Name = "King Beetle",
	Key = "KingBeetle",
	Spawner = "King Beetle Cave",
	Bees = 0,
}

const List = { CRAB, TUNNEL_BEAR, KING_BEETLE }

const ignored_until: { [string]: number? } = {}
const deaths: { [string]: number? } = {}
local love_since: number?
local last_goal: string?

const function Ignore(boss: BossInfo, seconds: number)
	ignored_until[boss.Task] = os.clock() + seconds
	deaths[boss.Task] = nil
end

--- True if there's a boss to fight, without looking at Baby Love
const function is_available(boss: BossInfo): boolean
	if Values[boss.Task] ~= true or os.clock() < (ignored_until[boss.Task] or 0) then
		return false
	elseif State.Bees < boss.Bees or boss.Field and not FieldNames[boss.Field] then
		return false
	end
	return Remotes.IsMobReady(boss.Spawner)
end

--- True if we should still collect Baby Love first. The ones we're already fighting don't wait
const function is_waiting_for_love(boss: BossInfo): boolean
	if not StateConfig.baby_love or Items[boss.Key] or Remotes.GetBuffInfo("Baby Love") then
		return false
	end
	return os.clock() - (love_since or os.clock()) < MAX_LOVE_WAIT
end

--- True if it should be fought right now
const function IsGoal(boss: BossInfo): boolean
	if not is_available(boss) or is_waiting_for_love(boss) then
		return false
	end
	--two of them can't be hurt during Robo Bear's Challenge, and Stick Bug is gone before they are
	return not RBC.GetChallenge(Remotes.Cache()) and not StickBug.Find()
end

const function GetGoal(): BossInfo?
	for _, boss in List do
		if IsGoal(boss) then
			return boss
		end
	end
	return nil
end

--- Returns true if it's time to give up for now
const function Died(boss: BossInfo): boolean
	const count = (deaths[boss.Task] or 0) + 1
	deaths[boss.Task] = count

	if count >= MAX_DEATHS then
		Ignore(boss, GIVE_UP_TIME)
		return true
	end
	return false
end

const function Defeated(boss: BossInfo)
	Ignore(boss, DEFEATED_TIME)
end

--- After a setting was changed
const function Retry(boss: BossInfo)
	ignored_until[boss.Task] = nil
	deaths[boss.Task] = nil
	love_since = nil
end

--- Has to run about once per second. Stops less important tasks as soon as there's a boss
const function Refresh()
	local available = false
	for _, boss in List do
		available = available or is_available(boss)
	end

	if not available or not StateConfig.baby_love then
		love_since = nil
	elseif not love_since then
		love_since = os.clock()
	end

	--its tokens go first while a boss waits for it
	const wants_love = StateConfig.baby_love_farm and love_since ~= nil and not Remotes.GetBuffInfo("Baby Love")
	Items.TaskPrioTokens["Baby Love"] = if wants_love then true else nil

	const goal = GetGoal()
	const name = if goal then goal.Task else nil
	if name and name ~= last_goal then
		Manager.CancelTask1(name)
	end
	last_goal = name
end

return {
	GIVE_UP_TIME = GIVE_UP_TIME,

	CRAB = CRAB,
	TUNNEL_BEAR = TUNNEL_BEAR,
	KING_BEETLE = KING_BEETLE,
	List = List,

	IsGoal = IsGoal,
	GetGoal = GetGoal,
	Ignore = Ignore,
	Died = Died,
	Defeated = Defeated,
	Retry = Retry,
	Refresh = Refresh,
}
