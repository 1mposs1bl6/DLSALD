--- Where the robots of a Robo Party are
const Types = require("@s/types")
const Config = require("@s/core/config")
const StateConfig = Config.State
const Manager = require("@s/core/manager")

const State = require("@s/state")
const Remotes = require("@s/remotes")
const Listeners = require("@s/core/listeners")

const Field = require("@s/movement/field")
const FieldNames = Field.FieldNames
const FieldAvailable = require("@s/features/field_available")
const HorizontalDistanceSquared = require("@s/movement/walk").HorizontalDistanceSquared

const ROUND_TIME = 180
--until all robots are there
const APPEAR_TIME = 6

--players don't get there in time if it's almost over
const FIELD_RANGE = 40
const COUNT_BONUS = 20

const MODULES: { read [string]: string } = {
	LocalCogmowers = "Party Cogmower",
	LocalCogturrets = "Party Cogturret",
	LocalMechsquitos = "Party Mechsquito",
	LocalMegaMechsquitos = "Party Mega Mechsquito",
}

export type Robot = {
	read Entity: Types.MowerEntity,
	read Name: string,
	read Field: string,
}

const inits: { [string]: any } = {}
const last_fields: { [unknown]: string? } = setmetatable({}, { __mode = "k" }) :: any
const ignored: { [string]: number? } = {}

local started_at, ends_at = -math.huge, 0
local left: number?

const function get_list(name: string): unknown
	if not inits[name] then
		const module = Remotes.LocalAnimation:FindFirstChild(name)
		if not module then
			return nil
		end
		inits[name] = (require :: any)(module).Init
	end
	--the game replaces this list when one of them dies
	return debug.getupvalue(inits[name], 1)
end

--- They stay in their field, but the flying ones can be next to it
const function find_field(entity: Types.MowerEntity): string?
	const pos = entity.Pos
	local field = Field.Find(pos)

	if not field and not last_fields[entity] then
		local best = FIELD_RANGE
		for _, area in Field.FieldSearch do
			const dx = math.max(area.min.X - pos.X, 0, pos.X - area.max.X)
			const dz = math.max(area.min.Z - pos.Z, 0, pos.Z - area.max.Z)
			const distance = math.sqrt(dx * dx + dz * dz)
			if distance < best then
				best = distance
				field = area.name
			end
		end
	end

	if field then
		last_fields[entity] = field
	end
	return last_fields[entity]
end

--- All robots we should kill
const function GetRobots(): { Robot }
	const robots: { Robot } = {}

	for module, kind in MODULES do
		const list = get_list(module)
		if type(list) ~= "table" then
			continue
		end

		for _, instance in list :: { Types.MowerInstance } do
			const entity = instance.Entity
			if entity and entity.Alive and string.find(instance.Model.Name, "Party", 1, true) then
				const field = find_field(entity)
				if field then
					table.insert(robots, { Entity = entity, Name = kind, Field = field })
				end
			end
		end
	end
	return robots
end

const function IsWanted(robot: Robot): boolean
	return not StateConfig.roboparty_mobs_bl[robot.Name]
end

--- The field to go to next, nil if there's nothing left for us
const function GetField(robots: { Robot }): string?
	const now = os.clock()
	const pos = State.Root.Position
	const current = Field.Find(pos)
	const counts: { [string]: number } = {}

	for _, robot in robots do
		const name = robot.Field
		if IsWanted(robot) and FieldNames[name] and FieldAvailable(name) and now >= (ignored[name] or 0) then
			counts[name] = (counts[name] or 0) + 1
		end
	end

	if current and counts[current] then
		return current
	end

	local best: string?
	local best_cost = math.huge
	for name, count in counts do
		const zone = (workspace.FlowerZones :: any)[name] :: BasePart
		const cost = math.sqrt(HorizontalDistanceSquared(zone.Position, pos)) - count * COUNT_BONUS
		if cost < best_cost then
			best = name
			best_cost = cost
		end
	end
	return best
end

const function IgnoreField(field: string, seconds: number)
	ignored[field] = os.clock() + seconds
end

--- True while a party is going on
const function IsRunning(): boolean
	return StateConfig.roboparty == true and os.clock() < ends_at
end

--- They need a moment to appear
const function IsStarting(): boolean
	return os.clock() - started_at < APPEAR_TIME
end

--- How many robots are left on the whole mountain
const function GetLeft(): number?
	return left
end

const function start(seconds: number, robots: number?)
	started_at = os.clock()
	ends_at = started_at + seconds
	left = robots
	table.clear(ignored)

	if StateConfig.roboparty then
		Manager.CancelTask1("roboparty")
	end
end

const function connect(name: string, fn: (data: any) -> ())
	const event = Remotes.Events:FindFirstChild(name)
	if event and event:IsA("RemoteEvent") then
		Listeners.Add(name, event.OnClientEvent:Connect(fn))
	end
end

--- Follows the parties as long as the setting is on
const function Refresh()
	if not StateConfig.roboparty then
		for _, name in { "RoboPartyStart", "RoboPartyUpdate", "RoboPartyEnd" } do
			Listeners.Disconnect(name)
		end
		ends_at = 0
		return
	end

	if not Listeners.Get("RoboPartyStart") then
		connect("RoboPartyStart", function(data)
			start(tonumber(data and data.RoundTime) or ROUND_TIME, tonumber(data and data.NumBots))
		end)
		connect("RoboPartyUpdate", function(data)
			left = tonumber(data and data.NumBots)
		end)
		connect("RoboPartyEnd", function()
			ends_at = 0
		end)
	end

	--it could have started before us
	if not IsRunning() and #GetRobots() > 0 then
		start(ROUND_TIME)
	end
end

return {
	GetRobots = GetRobots,
	IsWanted = IsWanted,
	GetField = GetField,
	IgnoreField = IgnoreField,
	IsRunning = IsRunning,
	IsStarting = IsStarting,
	GetLeft = GetLeft,
	Refresh = Refresh,
}
