const State = require("@s/state")
const StateConfig = require("@s/core/config").State

const Manager = require("@s/core/manager")
const EnabledTasks = Manager.EnabledTasks

const Services = require("@s/services")
const HttpService = Services.HttpService

const Field = require("@s/movement/field")
const FieldAvailable = require("@s/features/field_available")
const Bucket = require("@s/listeners/state").Items.WindyMob

const SAVE_PATH = `atlas/_windy_{Services.LocalPlayer.UserId}.json`
const DAY = 86400

--the game's day starts at 6:00 UTC (see ReplicatedStorage.CentralTime)
const DAY_OFFSET = 21600

--name of the part which flies around before the fight and between levels
const HIDDEN_NAME = "Windy"

export type WindyTarget = {
	read Pos: Vector3,
	read Field: string,
	read Level: number,
	--- She's in a field but there's nothing to attack yet
	read Hidden: boolean,
}

const Kills = { Day = 0, Amount = 0 }

--level of the last fight, she comes back one level higher
local last_level: number?

--field where she never came out of hiding, skipped until she moves or a fight starts
local ignored_field: string?

const function get_day(): number
	return math.floor((workspace:GetServerTimeNow() - DAY_OFFSET) / DAY)
end

if isfile(SAVE_PATH) then
	const ok, content = pcall(function()
		return HttpService:JSONDecode(readfile(SAVE_PATH))
	end)

	if ok and type(content) == "table" and type(content.Day) == "number" and type(content.Amount) == "number" then
		Kills.Day = content.Day
		Kills.Amount = content.Amount
	end
end

const function KillsToday(): number
	const day = get_day()
	if Kills.Day ~= day then
		Kills.Day = day
		Kills.Amount = 0
	end
	return Kills.Amount
end

const function AddKills(amount: number)
	Kills.Amount = KillsToday() + amount

	const console = State.Console
	if console then
		console.Log(`Windy Bee defeated ({Kills.Amount} today)`)
	end

	pcall(function()
		writefile(SAVE_PATH, HttpService:JSONEncode(Kills))
	end)
end

const function LimitReached(): boolean
	return StateConfig.windy_degrade and KillsToday() >= StateConfig.windy_max_kills
end

const function get_level(instance: Instance): number
	return tonumber(string.match(instance.Name, "%d+")) or 1
end

--- The old level can still be there for a moment when the next one appears
const function get_monster(): (Instance?, number)
	local best: Instance?
	local best_level = 0

	for instance in Bucket do
		const level = get_level(instance)
		if level > best_level then
			best = instance
			best_level = level
		end
	end
	return best, best_level
end

const function level_allowed(level: number): boolean
	return level >= StateConfig.windy_min and level <= StateConfig.windy_max
end

const function get_hidden(): BasePart?
	const bees = workspace:FindFirstChild("NPCBees")
	const bee = if bees then bees:FindFirstChild(HIDDEN_NAME) else nil

	if bee and bee:IsA("BasePart") then
		return bee
	elseif bee and bee:IsA("Model") then
		return bee.PrimaryPart or bee:FindFirstChildWhichIsA("BasePart", true)
	end
	return nil
end

--- If she's in the server, even if we don't want to or can't fight her
const function Exists(): boolean
	return next(Bucket) ~= nil or get_hidden() ~= nil
end

--- Returns nil if she isn't somewhere we want to fight her
const function Find(): WindyTarget?
	local part: BasePart?
	local level: number
	local hidden = false

	const instance, instance_level = get_monster()
	if instance then
		const root = instance:FindFirstChild("HumanoidRootPart")
		part = if root and root:IsA("BasePart") then root else nil
		level = instance_level
		last_level = level
		ignored_field = nil
	else
		part = get_hidden()
		hidden = true

		if not part then
			last_level = nil
			ignored_field = nil
		end
		level = if last_level then last_level + 1 else 1
	end

	if not part or not StateConfig.windy or LimitReached() or not level_allowed(level) then
		return nil
	end

	const field = Field.Find(part.Position)
	if not field or not FieldAvailable(field) or hidden and field == ignored_field then
		return nil
	end
	ignored_field = nil

	return {
		Pos = part.Position,
		Field = field,
		Level = level,
		Hidden = hidden,
	}
end

const function Ignore(field: string)
	ignored_field = field
end

--- Turns the task on if she's in the server, and stops less important tasks if she can be fought right now
const function Refresh()
	if not StateConfig.windy or not Exists() then
		EnabledTasks.windy = nil
		return
	end

	EnabledTasks.windy = true
	if Find() then
		Manager.CancelTask1("windy")
	end
end

return {
	Kills = Kills,
	KillsToday = KillsToday,
	AddKills = AddKills,
	LimitReached = LimitReached,

	Exists = Exists,
	Find = Find,
	Ignore = Ignore,
	Refresh = Refresh,
}
