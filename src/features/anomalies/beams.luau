const Player = require("@s/services").LocalPlayer

--default of the game, the real one is on every beam
const RADIUS = 13.5

--how far to stay away from red beams, more if they're about to shoot
const MARGIN = 3
const SHOT_MARGIN = 7
const SHOT_TIME = 2
const CHASE_MARGIN = 7

--a beam which follows us would corner us, so think further ahead
const CHASE_STEPS = 6
const CHASE_STEP_TIME = 0.15

const LOOK_AHEAD = 0.3
const DIRECTIONS = 16
const BLOCKED = 200

--part of the radius to stay in, and how fast to walk around in there
const INNER = 0.55
const WANDER_SPEED = 1.3

export type AnomalyBeam = {
	read Pos: Vector3,
	--- Where it'll be in a moment
	read Next: Vector3,
	read Radius: number,
	read Margin: number,
	--- How fast it follows us, nil if it doesn't
	read ChaseSpeed: number?,
}

type BeamPath = {
	read Words: string,
	read Start: number,
	read Points: { { number } },
}

const paths: { [Instance]: BeamPath? } = {}
local last_direction = Vector3.zero

const function get_number(instance: Instance, name: string): number?
	const value = instance:GetAttribute(name)
	return if type(value) == "number" then value else nil
end

--- "start;x,z,time;x,z,time" in server time, used when a red beam rushes through the field
const function read_path(node: Instance): BeamPath?
	const words = node:GetAttribute("RagePath")
	if type(words) ~= "string" or words == "" then
		paths[node] = nil
		return nil
	end

	const old = paths[node]
	if old and old.Words == words then
		return old
	end

	const parts = string.split(words, ";")
	const points: { { number } } = {}

	for i = 2, #parts do
		const values = string.split(parts[i], ",")
		const x, z, t = tonumber(values[1]), tonumber(values[2]), tonumber(values[3])
		if x and z and t then
			table.insert(points, { x, z, t })
		end
	end

	const path: BeamPath = {
		Words = words,
		Start = tonumber(parts[1]) or math.huge,
		Points = points,
	}
	paths[node] = path
	return path
end

const function get_path_position(path: BeamPath, elapsed: number, y: number): Vector3
	const points = path.Points

	for i = 2, #points do
		const from, to = points[i - 1], points[i]
		if elapsed <= to[3] then
			const duration = to[3] - from[3]
			const alpha = if duration > 0 then math.clamp((elapsed - from[3]) / duration, 0, 1) else 1
			return Vector3.new(from[1] + (to[1] - from[1]) * alpha, y, from[2] + (to[2] - from[2]) * alpha)
		end
	end

	const last = points[#points]
	return Vector3.new(last[1], y, last[2])
end

const function get_position(node: Instance, now: number, ahead: number): Vector3?
	const pos: Vector3? = node:GetAttribute("Pos") :: any
	if not pos then
		return nil
	end

	const path = read_path(node)
	if path and #path.Points >= 2 then
		const elapsed = now + ahead - path.Start
		const last = path.Points[#path.Points][3]

		if elapsed >= 0 and (elapsed <= last or get_number(node, "Rage") == 2) then
			return get_path_position(path, elapsed, pos.Y)
		end
	end

	const velocity: Vector3? = node:GetAttribute("Vel") :: any
	if not velocity then
		return pos
	end

	--the game sends the position a few times per second
	const at = get_number(node, "At")
	const age = if at then math.clamp(now - at, 0, 0.3) else 0
	return pos + velocity * (age + ahead)
end

const function read_beam(node: Instance, now: number): AnomalyBeam?
	const pos = get_position(node, now, 0)
	const next_pos = get_position(node, now, LOOK_AHEAD)
	if not pos or not next_pos then
		return nil
	end

	const pulse = get_number(node, "PulseAt")
	const shooting = pulse ~= nil and pulse > now - 0.5 and pulse - now < SHOT_TIME
	const chasing = get_number(node, "Chase") == Player.UserId

	const velocity: Vector3? = node:GetAttribute("Vel") :: any
	const follows = chasing and get_number(node, "Rage") ~= 2

	return {
		Pos = pos,
		Next = next_pos,
		ChaseSpeed = if follows and velocity then velocity.Magnitude else nil,
		Radius = get_number(node, "Radius") or RADIUS,
		Margin = if shooting then SHOT_MARGIN elseif chasing then CHASE_MARGIN else MARGIN,
	}
end

--- Returns the white beam and all red ones
const function Read(folder: Instance): (AnomalyBeam?, { AnomalyBeam })
	const now = workspace:GetServerTimeNow()
	const good_index = get_number(folder, "Good") or 1

	local good: AnomalyBeam?
	const red: { AnomalyBeam } = {}

	for _, node in folder:GetChildren() do
		const index = tonumber(string.match(node.Name, "^Beam(%d+)$"))
		const beam = if index then read_beam(node, now) else nil

		if not beam then
			continue
		elseif index == good_index then
			good = beam
		elseif node:GetAttribute("Dark") ~= true then
			table.insert(red, beam)
		end
	end

	return good, red
end

const function flat_distance(a: Vector3, b: Vector3): number
	const dx, dz = a.X - b.X, a.Z - b.Z
	return math.sqrt(dx * dx + dz * dz)
end

--- 0 if it's safe there
const function get_danger(pos: Vector3, red: { AnomalyBeam }): number
	local danger = 0
	for _, beam in red do
		const distance = math.min(flat_distance(pos, beam.Pos), flat_distance(pos, beam.Next)) - beam.Radius
		if distance < 0 then
			danger += BLOCKED - distance * 10
		elseif distance < beam.Margin then
			danger += (beam.Margin - distance) * 10
		end
	end
	return danger
end

const function clamp_to_field(pos: Vector3, center: Vector3, size: Vector3): Vector3
	const x, z = size.X / 2, size.Z / 2
	return Vector3.new(
		math.clamp(pos.X, center.X - x, center.X + x),
		pos.Y,
		math.clamp(pos.Z, center.Z - z, center.Z + z)
	)
end

--- Walks this way for a moment while the beams follow us, 0 if none of them gets us
const function get_chase_danger(
	pos: Vector3,
	direction: Vector3,
	speed: number,
	red: { AnomalyBeam },
	center: Vector3,
	size: Vector3
): number
	local danger = 0

	for _, beam in red do
		const chase_speed = beam.ChaseSpeed
		if not chase_speed then
			continue
		end

		local player_pos, beam_pos = pos, beam.Pos
		local closest = math.huge

		for i = 1, CHASE_STEPS do
			player_pos = clamp_to_field(player_pos + direction * speed * CHASE_STEP_TIME, center, size)

			const distance = flat_distance(player_pos, beam_pos)
			const alpha = if distance > 0.1 then math.min(1, chase_speed * CHASE_STEP_TIME / distance) else 1
			beam_pos = beam_pos:Lerp(Vector3.new(player_pos.X, beam_pos.Y, player_pos.Z), alpha)

			const left = flat_distance(player_pos, beam_pos) - beam.Radius
			closest = math.min(closest, left)
			if left < 0 then
				danger += BLOCKED * (1 - i / CHASE_STEPS / 2)
				break
			end
		end

		if closest >= 0 and closest < beam.Margin then
			danger += (beam.Margin - closest) * 10
		end
	end

	return danger
end

const function get_direction(index: number): Vector3
	const angle = index / DIRECTIONS * math.pi * 2
	return Vector3.new(math.cos(angle), 0, math.sin(angle))
end

--- The safest spot in the white beam. It keeps moving because flowers under us run out of pollen
const function get_target(good: AnomalyBeam, red: { AnomalyBeam }, center: Vector3, size: Vector3): Vector3
	const angle = os.clock() * WANDER_SPEED
	const radius = good.Radius * INNER
	const wander = good.Next + Vector3.new(math.cos(angle), 0, math.sin(angle)) * radius

	local best = clamp_to_field(wander, center, size)
	local best_score = get_danger(best, red)

	if best_score == 0 then
		return best
	end

	for i = 0, DIRECTIONS do
		const offset = if i == 0 then Vector3.zero else get_direction(i) * radius
		const spot = clamp_to_field(good.Next + offset, center, size)
		const score = get_danger(spot, red) + flat_distance(spot, wander) * 0.5

		if score < best_score then
			best = spot
			best_score = score
		end
	end

	return best
end

--- Which way to walk to stay in the white beam and out of the red ones, nil to stand still
const function GetDirection(
	folder: Instance,
	pos: Vector3,
	speed: number,
	center: Vector3,
	size: Vector3
): Vector3?
	const good, red = Read(folder)
	const target = if good then get_target(good, red, center, size) else pos
	const distance = flat_distance(pos, target)
	const danger = get_danger(pos, red)

	if danger == 0 and distance < 1.5 then
		return nil
	end

	const step = math.clamp(speed * 0.2, 3, 16)
	local best: Vector3?
	local best_score = math.huge

	const function try(direction: Vector3, length: number)
		const spot = pos + direction * length
		const inside = clamp_to_field(spot, center, size)

		local score = flat_distance(spot, target) - direction:Dot(last_direction) * 2
		score += get_danger(spot, red) + get_danger(pos + direction * (length / 2), red)
		score += flat_distance(spot, inside) * 20
		score += get_chase_danger(pos, direction, speed, red, center, size)

		if score < best_score then
			best = direction
			best_score = score
		end
	end

	if distance > 0.1 then
		try(Vector3.new(target.X - pos.X, 0, target.Z - pos.Z).Unit, math.min(step, distance))
	end
	for i = 1, DIRECTIONS do
		try(get_direction(i), step)
	end

	--waiting is better than walking into a red beam
	if danger < BLOCKED and best_score >= BLOCKED and danger < best_score then
		return nil
	end

	last_direction = best or Vector3.zero
	return best
end

const function GetLevel(folder: Instance): number
	return get_number(folder, "Level") or 1
end

const function GetPosition(folder: Instance): Vector3?
	const good = Read(folder)
	return if good then good.Pos else nil
end

const function Reset()
	table.clear(paths)
	last_direction = Vector3.zero
end

return {
	GetDirection = GetDirection,
	GetLevel = GetLevel,
	GetPosition = GetPosition,
	Reset = Reset,
}
