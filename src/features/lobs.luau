const Types = require("@s/types")
const Items = require("@s/listeners/state").Items
const LobPath = require("@s/remotes").LobPath

type Lob = {
	Flight: Types.LobFlight,
	StartTime: number,
	EndTime: number,
	Radius: number,
	Walls: Types.LobWalls?,
	WallBounces: number?,
	GroundBounces: number,
	Spots: { Vector3 },
}

--a lob that keeps bouncing is caught at one of its first landings
const MAX_LANDINGS = 3
const MAX_TURNS = 16

const Lobs: { [Types.LobId]: Lob? } = {}
const Bucket = Items.Lob

const function Forget(id: Types.LobId)
	const lob = Lobs[id]
	if lob then
		Lobs[id] = nil
		for _, pos in lob.Spots do
			Bucket[pos] = nil
		end
	end
end

--- Follows the flight like the game's own Lob effect to find where it can be caught
const function predict(lob: Lob)
	const path = assert(LobPath)
	const offset = os.clock() - workspace:GetServerTimeNow()

	for _, pos in lob.Spots do
		Bucket[pos] = nil
	end
	table.clear(lob.Spots)

	local flight, start = lob.Flight, lob.StartTime
	local walls, wall_bounces = lob.Walls, lob.WallBounces
	local ground_bounces = lob.GroundBounces
	local fall_start = start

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
			const spot = Vector3.new(flight.GoalX, flight.FloorY, flight.GoalZ)

			lob.EndTime = start + land_age
			table.insert(lob.Spots, spot)

			Bucket[spot] = {
				Start = fall_start + offset,
				End = lob.EndTime + offset,
			}

			if kind ~= "Land" or #lob.Spots >= MAX_LANDINGS then
				break
			end

			local rebound_age: number
			rebound_age, pos, velocity = path.Rebound(flight, lob.Radius)

			start += rebound_age
			fall_start = start
			ground_bounces -= 1
		end

		flight = path.MakeFrom(pos, velocity, flight.Gravity, flight.FloorY, flight.TopY)
	end
end

const function on_new(data: Types.LobEventData)
	const start, goal, id = data.Start, data.Goal, data.ID
	if not LobPath or id == nil or not start or not goal then
		return
	end

	const now = workspace:GetServerTimeNow()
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
		Spots = {},
	}

	Lobs[id] = lob
	predict(lob)
end

const function on_bounce(data: Types.LobEventData)
	const lob = if data.Bounce ~= nil then Lobs[data.Bounce] else nil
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

	predict(lob)
end

--- Returns true if there is a new place to catch a lob at
const function Track(data: Types.LobEventData): boolean
	if data.Caught ~= nil then
		Forget(data.Caught)
		return false
	elseif data.Bounce ~= nil then
		on_bounce(data)
	else
		on_new(data)
	end
	return next(Bucket) ~= nil
end

return {
	Track = Track,
}
