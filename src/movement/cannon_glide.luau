const State = require("@s/state")
const StateConfig = require("@s/core/config").State
const Cache = require("@s/remotes").Cache
const PreRender = require("@s/services").RunService.PreRender

const Movement = require("@s/movement")
const GetPath = require("@s/movement/pathfinding").GetPath
const ToggleGlider = require("@s/movement/pathfinding/glide").Toggle
const UseToy = require("@s/movement/pathfinding/paths/toys")
const ShiftLock = require("@s/movement/face").ShiftLock

const Walk = require("@s/movement/walk")
const DistanceSq = Walk.HorizontalDistanceSquared
const Stopped = Walk.Stopped

type Equipment = {
	read Speed: number,
	read FallSpeed: number,
}

--see ReplicatedStorage.Parachutes
const EQUIPMENT: { [string]: Equipment? } = {
	Glider = { Speed = 70, FallSpeed = 24 },
	Parachute = { Speed = 30, FallSpeed = 14 },
}

--how fast it slows down to the walk speed after closing, same as in pathfinding/glide
const SPEED_CHANGE = 145

--a bit less, so there is time to correct mistakes
const BRAKING = 100

--game blocks opening until 0.2s after falling
const MIN_OPEN_TIME = 0.35
const MAX_FLIGHT_TIME = 15

--extra height so it doesn't hit the edge, falling the rest is quick
const HEIGHT_MARGIN = 16

--the npc can be talked to from the same distance
const LANDING_RANGE = 9
const LANDING_HEIGHT = 10

--- `velocity`: vertical, negative while falling
const function fall_time(velocity: number, height: number): number
	const gravity = workspace.Gravity
	return (math.sqrt(velocity * velocity + 2 * gravity * math.max(height, 0)) + velocity) / gravity
end

--- How far it goes after closing, until it lands
const function coast_distance(speed: number, walk_speed: number, time: number): number
	const slowing = math.min(time, math.max(speed - walk_speed, 0) / SPEED_CHANGE)
	const slowest = math.min(speed, walk_speed)
	return speed * slowing - SPEED_CHANGE / 2 * slowing * slowing + slowest * (time - slowing)
end

--- `platform`: position on the ground of the high place
const function IsThere(platform: Vector3): boolean
	const pos = State.Root.Position
	const height = pos.Y - platform.Y
	return height >= 0 and height <= LANDING_HEIGHT and DistanceSq(pos, platform) <= LANDING_RANGE * LANDING_RANGE
end

--- The cannon's speed isn't the same for everyone, so this looks at where we are in every frame instead of using timings
const function fly(platform: Vector3, equipment: Equipment): boolean
	const character, humanoid, root = State.Character, State.Humanoid, State.Root
	const speed, fall_speed = equipment.Speed, equipment.FallSpeed

	const target_y = platform.Y + humanoid.HipHeight + root.Size.Y / 2
	const started = os.clock()
	local opening, opened, closing, closed = false, false, false, false

	while os.clock() - started < MAX_FLIGHT_TIME do
		if Stopped(humanoid) then
			humanoid.Jump = false
			return false
		end

		const elapsed = os.clock() - started
		if elapsed > MIN_OPEN_TIME and humanoid.FloorMaterial ~= Enum.Material.Air then
			break
		end

		const position, velocity = root.Position, root.AssemblyLinearVelocity
		const offset = Vector3.new(platform.X - position.X, 0, platform.Z - position.Z)
		const remaining = offset.Magnitude
		const height = position.Y - target_y

		if not opened then
			--opening stops the launch, so wait until we're high enough to glide the rest
			if elapsed >= MIN_OPEN_TIME then
				opening = opening
					or height >= remaining * fall_speed / speed + HEIGHT_MARGIN
					or velocity.Y <= 0
			end

			if opening then
				opened = ToggleGlider(humanoid, root, true)
			end
		else
			if not closing then
				const coast = coast_distance(speed, humanoid.WalkSpeed, fall_time(-fall_speed, height))
				closing = remaining < 4 or remaining <= coast and velocity:Dot(offset) > 0
			end

			local power = 1

			--already while it's closing, that takes a few frames
			if closing then
				--as fast as we can still stop above it, or fast enough to arrive when we land
				const time = math.max(fall_time(velocity.Y, height), 0.05)
				const wanted = math.max(remaining / time, math.sqrt(2 * BRAKING * remaining))
				power = math.min(wanted / humanoid.WalkSpeed, 1)
			end
			humanoid:Move(if remaining > 1 then offset.Unit * power else Vector3.zero, false)

			if closing and not closed then
				closed = ToggleGlider(humanoid, root, false)
			end
		end

		PreRender:Wait()
	end

	humanoid.Jump = false
	humanoid:Move(Vector3.zero, false)

	if not Walk.WaitUntilLanded(character, humanoid) then
		return false
	end

	--it can land close to the edge
	if math.abs(root.Position.Y - target_y) <= LANDING_HEIGHT then
		Walk.WalkTo(humanoid, root, platform, 5, false)
	end
	return IsThere(platform)
end

--- Gets to a high place without a walking route: flies up with the Red Cannon and glides down to it.
--- The second result says what went wrong, nil if it was only cancelled
const function CannonGlide(platform: Vector3): (boolean, string?)
	const equipment = EQUIPMENT[Cache().EquippedParachute]
	if not equipment then
		return false, "you need to equip a Glider or Parachute"
	end

	const cannon = workspace.Toys:FindFirstChild("Red Cannon")
	const start = if cannon then cannon:FindFirstChild("Platform") else nil

	if not start or not start:IsA("BasePart") then
		return false, "the Red Cannon isn't in this server"
	elseif not Movement.GummyLeave() then
		return false, nil
	end

	const function result(message: string): (boolean, string?)
		return false, if State.Context.Cancelled or State.Humanoid.Health <= 0 then nil else message
	end

	if (State.Root.Position - start.Position).Magnitude > 9 then
		const path = GetPath(State.Root.Position, start.Position, false, StateConfig.jump_shortcuts)

		--pathfinding without a route would reset the character
		if not path or not Movement.Move(start.Position, "Red Cannon", path, true) then
			return result("couldn't walk to the Red Cannon")
		end
	end

	if not ShiftLock(false) or not UseToy("Red Cannon") then
		return result("the Red Cannon can't be used (it needs 25 discovered bees)")
	end

	if fly(platform, equipment) then
		return true, nil
	end
	return result("the flight from the Red Cannon missed")
end

return {
	Go = CannonGlide,
	IsThere = IsThere,
}
