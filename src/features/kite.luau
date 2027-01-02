--- Running away from one monster which chases us, without leaving the field or getting cornered
const Types = require("@s/types")
const TokensIdMap = require("@s/listeners/state").Items.TokensIdMap

--how far we look ahead
const STEP = 0.2
const STEPS = 12

--goals to choose from
const COLUMNS = 7
const ROWS = 7
const EDGE = 3

--faster than this means it jumps at us, it can't turn while it does that
const JUMP_SPEED = 30
const JUMP_STEPS = 4

const CORNER_COST = 60
const FAR_COST = 6
const TURN_COST = 25
const SAME_RANGE = 12
const EXIT_RANGE = 15
const TOKEN_BONUS = 40

--it can start chasing us at any time, this is how much faster than now we expect it to be
const SPEED_MARGIN = 6
const SPEED_TIME = 0.4

export type KiteMonster = {
	read Pos: Vector3,
	read Velocity: Vector3,
	--- Fastest speed it can walk with
	read Speed: number,
}

export type KiteRange = {
	--- We don't want to be closer than this
	read Safe: number,
	--- Bees stop fighting if we're farther away than this
	read Max: number,
}

--- Where we can run to
type KiteArea = {
	read X: number,
	read Z: number,
	read HalfX: number,
	read HalfZ: number,
}

local goal_x: number?, goal_z: number?

--how fast it comes closer, it can also be after someone else
local approach: number?
local last_update = 0

const function get_chase_speed(pos: Vector3, monster: KiteMonster): number
	const dx, dz = pos.X - monster.Pos.X, pos.Z - monster.Pos.Z
	const distance = math.max(0.1, math.sqrt(dx * dx + dz * dz))
	const closing = math.max(0, (monster.Velocity.X * dx + monster.Velocity.Z * dz) / distance)

	const now = os.clock()
	const last = approach or monster.Speed
	const new = last + (closing - last) * math.min(1, (now - last_update) / SPEED_TIME)

	approach = new
	last_update = now
	return math.min(monster.Speed, new + SPEED_MARGIN)
end

--- The corner which leads away from it
const function get_exit(x: number, z: number, mx: number, mz: number, area: KiteArea): (number, number)
	const ox, oz = mx - x, mz - z
	const distance = math.max(0.1, math.sqrt(ox * ox + oz * oz))
	local best_x, best_z = x, z
	local best = math.huge

	for side_x = -1, 1, 2 do
		for side_z = -1, 1, 2 do
			const cx, cz = area.X + area.HalfX * side_x, area.Z + area.HalfZ * side_z
			const dx, dz = cx - x, cz - z
			const length = math.sqrt(dx * dx + dz * dz)

			if length > EXIT_RANGE then
				const angle = (dx * ox + dz * oz) / (length * distance)
				if angle < best then
					best = angle
					best_x, best_z = cx, cz
				end
			end
		end
	end
	return best_x, best_z
end

--- Lower is better
const function rate(
	pos: Vector3,
	to_x: number,
	to_z: number,
	speed: number,
	monster: KiteMonster,
	chase_speed: number,
	range: KiteRange,
	area: KiteArea
): number
	local run_x, run_z = to_x, to_z
	local x, z = pos.X, pos.Z
	local mx, mz = monster.Pos.X, monster.Pos.Z
	const vx, vz = monster.Velocity.X, monster.Velocity.Z
	const jumping = vx * vx + vz * vz > JUMP_SPEED * JUMP_SPEED

	const walk, chase = speed * STEP, chase_speed * STEP
	const safe, max = range.Safe, range.Max
	local cost = 0

	for i = 1, STEPS do
		const dx, dz = run_x - x, run_z - z
		const left = math.sqrt(dx * dx + dz * dz)
		if left > walk then
			x += dx / left * walk
			z += dz / left * walk
		else
			--we don't stop there
			x, z = run_x, run_z
			run_x, run_z = get_exit(x, z, mx, mz, area)
		end

		local ox, oz = x - mx, z - mz
		if jumping and i <= JUMP_STEPS then
			mx += vx * STEP
			mz += vz * STEP
		else
			const distance = math.sqrt(ox * ox + oz * oz)
			if distance > chase then
				mx += ox / distance * chase
				mz += oz / distance * chase
			end
		end

		ox, oz = x - mx, z - mz
		const distance = math.sqrt(ox * ox + oz * oz)
		if distance < safe then
			cost += (safe - distance) ^ 2
		elseif distance > max then
			cost += (distance - max) * FAR_COST
		end
	end
	return cost
end

--- The best place to run to
const function GetGoal(
	pos: Vector3,
	speed: number,
	monster: KiteMonster,
	range: KiteRange,
	area: Types.DodgeArea,
	tokens: Types.FieldBucket?
): Vector3
	const center = area.Center
	const half_x, half_z = area.HalfX - EDGE, area.HalfZ - EDGE
	const chase_speed = get_chase_speed(pos, monster)
	const bounds: KiteArea = { X = center.X, Z = center.Z, HalfX = half_x, HalfZ = half_z }

	local best_x, best_z = pos.X, pos.Z
	local best = math.huge

	const function try(x: number, z: number, bonus: number)
		local cost = rate(pos, x, z, speed, monster, chase_speed, range, bounds) - bonus
		const corner = math.abs(x - center.X) / half_x * math.abs(z - center.Z) / half_z
		cost += corner * corner * CORNER_COST

		if goal_x and goal_z and math.abs(x - goal_x) + math.abs(z - goal_z) > SAME_RANGE then
			cost += TURN_COST
		end

		if cost < best then
			best = cost
			best_x, best_z = x, z
		end
	end

	for column = 0, COLUMNS - 1 do
		const x = center.X - half_x + 2 * half_x * column / (COLUMNS - 1)
		for row = 0, ROWS - 1 do
			try(x, center.Z - half_z + 2 * half_z * row / (ROWS - 1), 0)
		end
	end

	if tokens then
		const now = os.clock()

		for _, bucket in { tokens.PriorityToken, tokens.BuffToken, tokens.TokenLink, tokens.Token } :: any do
			for id, entry in bucket do
				const spot: Vector3 = if typeof(entry) == "Vector3" then entry else entry.Pos
				const dx, dz = spot.X - pos.X, spot.Z - pos.Z
				const token = TokensIdMap[id]

				if
					math.abs(spot.X - center.X) <= half_x
					and math.abs(spot.Z - center.Z) <= half_z
					and math.abs(spot.Y - pos.Y) < 8
					and not (token and token.End - now < math.sqrt(dx * dx + dz * dz) / speed)
				then
					try(spot.X, spot.Z, TOKEN_BONUS)
				end
			end
		end
	end

	goal_x, goal_z = best_x, best_z
	return Vector3.new(best_x, pos.Y, best_z)
end

const function Reset()
	goal_x, goal_z = nil, nil
	approach = nil
	last_update = os.clock()
end

return {
	GetGoal = GetGoal,
	Reset = Reset,
}
