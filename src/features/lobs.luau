const Types = require("@s/types")
const Items = require("@s/listeners/state").Items
const LobPath = require("@s/remotes").LobPath

const StateConfig = require("@s/core/config").Values
const StateQuests = require("@s/features/quests").State
const LobTypes = require("@s/utils/constants/lobs")

type Lob = {
	Flight: Types.LobFlight,
	StartTime: number,
	EndTime: number,
	Radius: number,
	Walls: Types.LobWalls?,
	WallBounces: number?,
	GroundBounces: number,
	Icon: string?,
}

--a lob that keeps bouncing is caught at one of its first landings
const MAX_LANDINGS = 3
const MAX_TURNS = 16

--the game catches a lob within 9 studs
const CATCH_RANGE = 8

--the switch of each kind of lob
const icon_keys: { [string]: string? } = {}
for _, lob in LobTypes do
	if lob.Icon ~= "" then
		icon_keys[lob.Icon] = "lobs_" .. string.lower((string.gsub(lob.Name, " ", "_")))
	end
end

const Lobs: { [Types.LobId]: Lob? } = {}
const Bucket = Items.Lob

const function Forget(id: Types.LobId)
	Lobs[id] = nil
	Bucket[id] = nil
end

--- Returns nil if this kind of lob shouldn't be caught right now
const function GetPriority(icon: string?): number?
	const key = if icon then icon_keys[icon] else nil

	if StateConfig.lobs and key and StateConfig[key] then
		const prio = StateConfig[key .. "_prio"]
		return if type(prio) == "number" then prio else 0
	end
	return if StateConfig.quest_lobs and StateQuests.Lobs then 0 else nil
end

--- The first place it lands at that can be reached in time, and when
const function GetSpot(data: Types.LobData, from: Vector3, walk_speed: number): (Vector3?, number)
	const now = os.clock()

	for _, spot in data.Spots do
		const left = spot.End - now
		if left <= 0 then
			continue
		end

		const dx, dz = spot.Pos.X - from.X, spot.Pos.Z - from.Z
		if math.sqrt(dx * dx + dz * dz) - CATCH_RANGE <= left * walk_speed then
			return spot.Pos, spot.End
		end
	end
	return nil, 0
end

--- Follows the flight like the game's own Lob effect to find where it can be caught
const function predict(id: Types.LobId, lob: Lob)
	const path = assert(LobPath)
	const offset = os.clock() - workspace:GetServerTimeNow()

	const spots: { Types.LobSpot } = {}

	local flight, start = lob.Flight, lob.StartTime
	local walls, wall_bounces = lob.Walls, lob.WallBounces
	local ground_bounces = lob.GroundBounces

	for _ = 1, MAX_TURNS do
		const kind, age = path.NextTurn(flight, lob.Radius, walls, ground_bounces > 0)
		local pos: Vector3, velocity: Vector3

		if kind == "Wall" and age and walls then
			pos, velocity = path.Reflect(flight, age, walls, lob.Radius)
			start += age

			if wall_bounces then
				wall_bounces -= 1
				if wall_bounces <= 0 then
					walls = nil
				end
			end
		else
			const land_age = if kind == "Land" and age then age else flight.TimeFloor
			lob.EndTime = start + land_age

			table.insert(spots, {
				Pos = Vector3.new(flight.GoalX, flight.FloorY, flight.GoalZ),
				End = lob.EndTime + offset,
			})

			if kind ~= "Land" or #spots >= MAX_LANDINGS then
				break
			end

			local rebound_age: number
			rebound_age, pos, velocity = path.Rebound(flight, lob.Radius)

			start += rebound_age
			ground_bounces -= 1
		end

		flight = path.MakeFrom(pos, velocity, flight.Gravity, flight.FloorY, flight.TopY)
	end

	const first = spots[1]
	Bucket[id] = if first
		then {
			End = lob.EndTime + offset,
			Pos = first.Pos,
			Icon = lob.Icon,
			Spots = spots,
		}
		else nil
end

const function on_new(data: Types.LobEventData)
	const start, goal, id = data.Start, data.Goal, data.ID
	if id == nil or not start or not goal or not GetPriority(data.Icon) then
		return
	end

	const now = workspace:GetServerTimeNow()
	if not LobPath then
		--without the game's flight code only the first landing is known
		const left = (data.StartTime or now) + (data.FlightTime or 2) - now
		const land = os.clock() + left

		Bucket[id] = {
			End = land,
			Pos = goal,
			Icon = data.Icon,
			Spots = { { Pos = goal, End = land } },
		}
		return
	end

	for old_id, lob in Lobs do
		if lob.EndTime < now then
			Forget(old_id)
		end
	end
	Forget(id)

	const lob: Lob = {
		Flight = LobPath.Make(
			start,
			goal,
			data.FloorY or start.Y - 3,
			data.TopY,
			data.PeakHeight,
			data.FlightTime
		),
		StartTime = data.StartTime or now,
		EndTime = now,
		Radius = (data.Size or LobPath.BALL_DIAMETER) / 2,
		Walls = data.Walls,
		WallBounces = if data.WallBounces and data.WallBounces >= 1 then math.floor(data.WallBounces) else nil,
		GroundBounces = math.floor(data.GroundBounces or 0),
		Icon = data.Icon,
	}

	Lobs[id] = lob
	predict(id, lob)
end

const function on_bounce(id: Types.LobId, data: Types.LobEventData)
	const lob = Lobs[id]
	const pos, velocity, gravity = data.Pos, data.Velocity, data.Gravity

	if not LobPath or not lob or not pos or not velocity or not gravity then
		return
	end

	const old = lob.Flight
	lob.Flight = LobPath.MakeFrom(pos, velocity, gravity, data.FloorY or old.FloorY, data.TopY or old.TopY)
	lob.StartTime = data.StartTime or workspace:GetServerTimeNow()

	if data.GroundBounces then
		lob.GroundBounces = math.floor(data.GroundBounces)
	end

	if data.WallBounces then
		lob.WallBounces = math.floor(data.WallBounces)
		if data.WallBounces < 1 then
			lob.Walls = nil
		end
	end

	predict(id, lob)
end

--- Returns true if there is a new place to catch a lob at
const function Track(data: Types.LobEventData): boolean
	if data.Caught ~= nil then
		Forget(data.Caught)
		return false
	elseif data.Bounce ~= nil then
		on_bounce(data.Bounce, data)
	else
		on_new(data)
	end
	return next(Bucket) ~= nil
end

return {
	Track = Track,
	GetPriority = GetPriority,
	GetSpot = GetSpot,
}
