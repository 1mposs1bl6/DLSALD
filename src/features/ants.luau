const Types = require("@s/types")
const Items = require("@s/listeners/state").Items
const Mobs = Items.Mob
const AntFire = Items.AntFire
const Tokens = Items.Field.None
const TokensIdMap = Items.TokensIdMap

const FIELD_NAME = "Ant Field"

--how close they have to be to hurt us (AttackRadius in the game), and how much they hurt
const ANTS: { [string]: { Radius: number, Damage: number }? } = {
	Ant = { Radius = 4.5, Damage = 40 },
	["Fire Ant"] = { Radius = 4.5, Damage = 40 },
	["Army Ant"] = { Radius = 7, Damage = 40 },
	["Flying Ant"] = { Radius = 7, Damage = 40 },
	["Giant Ant"] = { Radius = 12, Damage = 60 },
}

const ANT_MARGIN = 4
const ANT_LOOK_AHEAD = 0.7

const FIRE = { Radius = 3.5, Margin = 1.5, Damage = 30 }
const MOWER = { Radius = 8, Margin = 4, Damage = 50 }
const MOWER_LOOK_AHEAD = 1.5
const LANES = 3

--flames further away don't matter yet
const NEAR = 28

const DIRECTIONS = 16
const OUTSIDE_COST = 20
const BLOCKED = 200

const TARGET_RANGE = 3
const TARGET_TIME = 3
const TOKEN_RANGE = 45
const WANDER_TRIES = 14
const EDGE = 2

--- Something that hurts between two points
export type AntZone = {
	read AX: number,
	read AZ: number,
	read BX: number,
	read BZ: number,
	read Radius: number,
	read Margin: number,
	read Damage: number,
}

type Tracked = { X: number, Z: number, VX: number, VZ: number, Time: number }

const tracked: { [Instance]: Tracked? } = setmetatable({}, { __mode = "k" }) :: any
const door_colors: { [Instance]: Color3? } = setmetatable({}, { __mode = "k" }) :: any

local target: Vector3?
local target_token: number?
local target_end = 0
local last_x, last_z = 0, 0

const function get_zone(): BasePart
	return (workspace.FlowerZones :: any)[FIELD_NAME]
end

const function is_inside(pos: Vector3, padding: number): boolean
	const zone = get_zone()
	const center, size = zone.Position, zone.Size
	return math.abs(pos.X - center.X) <= size.X / 2 + padding
		and math.abs(pos.Z - center.Z) <= size.Z / 2 + padding
		and math.abs(pos.Y - center.Y) <= 40
end

const function get_part(instance: Instance): BasePart?
	if instance:IsA("BasePart") then
		return instance
	end

	const root = instance:FindFirstChild("HumanoidRootPart") or instance:FindFirstChild("Root")
	if root and root:IsA("BasePart") then
		return root
	end
	return instance:FindFirstChildWhichIsA("BasePart", true)
end

--- Some of them are moved without physics, so the speed comes from how far they got
const function track(part: BasePart, now: number): Tracked
	const pos = part.Position
	local info = tracked[part]

	if not info then
		const velocity = part.AssemblyLinearVelocity
		const new: Tracked = { X = pos.X, Z = pos.Z, VX = velocity.X, VZ = velocity.Z, Time = now }
		tracked[part] = new
		return new
	end

	const elapsed = now - info.Time
	if elapsed >= 0.1 then
		info.VX = (pos.X - info.X) / elapsed
		info.VZ = (pos.Z - info.Z) / elapsed
		info.X, info.Z, info.Time = pos.X, pos.Z, now
	end
	return info
end

const function add_zone(
	zones: { AntZone },
	pos: Vector3,
	to_x: number,
	to_z: number,
	kind: { Radius: number, Damage: number },
	margin: number
)
	table.insert(zones, {
		AX = pos.X,
		AZ = pos.Z,
		BX = to_x,
		BZ = to_z,
		Radius = kind.Radius,
		Margin = margin,
		Damage = kind.Damage,
	})
end

--- Name without the level, nil if it's not one of the ants in the challenge
const function get_ant_type(name: string): string?
	const ant_type = string.match(name, "^(.-) %(Lvl") or name
	return if ANTS[ant_type] then ant_type else nil
end

--- The doors blink red before a mower comes out of them
const function is_door_red(door: BasePart): boolean
	const color = door.Color
	const normal = door_colors[door]

	if not normal then
		door_colors[door] = color
		return false
	end
	return color ~= normal and color.R > 0.5 and color.R > color.G * 1.6 and color.R > color.B * 1.6
end

const function add_lanes(zones: { AntZone }, toy: Instance)
	const walls = toy:FindFirstChild("Walls")
	const model = toy:FindFirstChild("Model")
	const hole = if model then model:FindFirstChild("Hole") else nil

	if not walls or not hole then
		return
	end

	for i = 1, LANES do
		const from, to = hole:FindFirstChild(`Door{i}Pos1`), hole:FindFirstChild(`Door{i}Pos2`)
		if not from or not to or not from:IsA("Attachment") or not to:IsA("Attachment") then
			continue
		end

		for _, name in { "WallLeft", "WallRight" } do
			const wall = walls:FindFirstChild(name)
			const door = if wall then wall:FindFirstChild(`Door{i}`) else nil

			if door and door:IsA("BasePart") and is_door_red(door) then
				const goal = to.WorldPosition
				add_zone(zones, from.WorldPosition, goal.X, goal.Z, MOWER, MOWER.Margin)
				break
			end
		end
	end
end

--- Returns everything that can hurt us near `pos`, and how many ants are alive
const function Read(toy: Instance, pos: Vector3): ({ AntZone }, number)
	const now = os.clock()
	const zones: { AntZone } = {}
	local alive = 0

	for instance in Mobs do
		const ant_type = get_ant_type(instance.Name)
		const kind = if ant_type then ANTS[ant_type] else nil
		const part = if kind then get_part(instance) else nil

		if kind and part and is_inside(part.Position, 25) then
			const info = track(part, now)
			const ant_pos = part.Position
			alive += 1

			-- stylua: ignore
			add_zone(zones, ant_pos, ant_pos.X + info.VX * ANT_LOOK_AHEAD, ant_pos.Z + info.VZ * ANT_LOOK_AHEAD,
				kind, ANT_MARGIN)
		end
	end

	for flower in AntFire do
		if flower:IsA("BasePart") then
			const fire_pos = flower.Position
			if math.abs(fire_pos.X - pos.X) < NEAR and math.abs(fire_pos.Z - pos.Z) < NEAR then
				add_zone(zones, fire_pos, fire_pos.X, fire_pos.Z, FIRE, FIRE.Margin)
			end
		end
	end

	const obstacles = toy:FindFirstChild("Obstacles")
	for _, mower in if obstacles then obstacles:GetChildren() else {} do
		const part = get_part(mower)
		if part then
			const info = track(part, now)
			const mower_pos = part.Position

			-- stylua: ignore
			add_zone(zones, mower_pos, mower_pos.X + info.VX * MOWER_LOOK_AHEAD, mower_pos.Z + info.VZ * MOWER_LOOK_AHEAD,
				MOWER, MOWER.Margin)
		end
	end

	add_lanes(zones, toy)
	return zones, alive
end

--- 0 if it's safe there
const function GetDanger(x: number, z: number, zones: { AntZone }): number
	local danger = 0

	for _, zone in zones do
		const ax, az = zone.AX, zone.AZ
		const dx, dz = zone.BX - ax, zone.BZ - az
		const length = dx * dx + dz * dz

		-- stylua: ignore
		const t = if length > 0 then math.clamp(((x - ax) * dx + (z - az) * dz) / length, 0, 1) else 0
		const ox, oz = x - (ax + dx * t), z - (az + dz * t)
		const distance = math.sqrt(ox * ox + oz * oz) - zone.Radius

		if distance < 0 then
			danger += BLOCKED * zone.Damage / 40 - distance * 10
		elseif distance < zone.Margin then
			danger += (zone.Margin - distance) * 10
		end
	end

	return danger
end

const function find_token(pos: Vector3, speed: number, zones: { AntZone }): (Vector3?, number?)
	const now = os.clock()
	local best: Vector3?, best_id: number?
	local best_distance = TOKEN_RANGE

	for _, bucket in { Tokens.PriorityToken, Tokens.BuffToken, Tokens.TokenLink, Tokens.Token, Tokens.TreatToken } :: any do
		for id, entry in bucket do
			const spot: Vector3 = if typeof(entry) == "Vector3" then entry else entry.Pos
			const dx, dz = spot.X - pos.X, spot.Z - pos.Z
			const distance = math.sqrt(dx * dx + dz * dz)
			const token = TokensIdMap[id]

			if
				distance < best_distance
				and math.abs(spot.Y - pos.Y) < 8
				and is_inside(spot, 0)
				and not (token and token.End - now < distance / speed)
				and GetDanger(spot.X, spot.Z, zones) == 0
			then
				best, best_id, best_distance = spot, id, distance
			end
		end
	end

	return best, best_id
end

--- A safe spot somewhere else in the field, flowers under us run out of pollen
const function find_flower(pos: Vector3, zones: { AntZone }): Vector3
	const zone = get_zone()
	const center, size = zone.Position, zone.Size
	const half_x, half_z = math.max(1, size.X / 2 - EDGE), math.max(1, size.Z / 2 - EDGE)

	local best = center
	local best_score = math.huge

	for _ = 1, WANDER_TRIES do
		const x = center.X + (math.random() * 2 - 1) * half_x
		const z = center.Z + (math.random() * 2 - 1) * half_z
		const dx, dz = x - pos.X, z - pos.Z
		const distance = math.sqrt(dx * dx + dz * dz)

		const score = GetDanger(x, z, zones) + distance * 0.5 + (if distance < 8 then 50 else 0)
		if score < best_score then
			best = Vector3.new(x, pos.Y, z)
			best_score = score
		end
	end

	return best
end

const function get_target(pos: Vector3, speed: number, zones: { AntZone }): Vector3
	const now = os.clock()
	const old = target

	if old and now < target_end and not (target_token and not TokensIdMap[target_token]) then
		const dx, dz = old.X - pos.X, old.Z - pos.Z
		if dx * dx + dz * dz > TARGET_RANGE * TARGET_RANGE and GetDanger(old.X, old.Z, zones) < BLOCKED then
			return old
		end
	end

	local new: Vector3?
	new, target_token = find_token(pos, speed, zones)

	const result = new or find_flower(pos, zones)
	target = result
	target_end = now + TARGET_TIME
	return result
end

--- Which way to walk to collect pollen and tokens without getting hurt, nil to stand still
const function GetDirection(pos: Vector3, speed: number, zones: { AntZone }): Vector3?
	const goal = get_target(pos, speed, zones)
	const zone = get_zone()
	const center, size = zone.Position, zone.Size
	const half_x, half_z = size.X / 2, size.Z / 2

	const x, z = pos.X, pos.Z
	const gx, gz = goal.X - x, goal.Z - z
	const distance = math.sqrt(gx * gx + gz * gz)
	const step = math.clamp(speed * 0.35, 4, 14)

	local best_x, best_z = 0, 0
	--standing still
	local best_score = GetDanger(x, z, zones) * 3 + distance + step

	const function try(dx: number, dz: number, length: number)
		const end_x, end_z = x + dx * length, z + dz * length
		const out_x = math.max(0, math.abs(end_x - center.X) - half_x)
		const out_z = math.max(0, math.abs(end_z - center.Z) - half_z)
		const left_x, left_z = goal.X - end_x, goal.Z - end_z

		local score = math.sqrt(left_x * left_x + left_z * left_z) - (dx * last_x + dz * last_z) * 2
		score += (out_x + out_z) * OUTSIDE_COST

		for i = 1, 3 do
			score += GetDanger(x + dx * length * i / 3, z + dz * length * i / 3, zones)
		end

		if score < best_score then
			best_x, best_z = dx, dz
			best_score = score
		end
	end

	if distance > 0.1 then
		try(gx / distance, gz / distance, math.min(step, distance))
	end
	for i = 1, DIRECTIONS do
		const angle = i / DIRECTIONS * math.pi * 2
		try(math.cos(angle), math.sin(angle), step)
	end

	last_x, last_z = best_x, best_z
	return if best_x == 0 and best_z == 0 then nil else Vector3.new(best_x, 0, best_z)
end

const function Reset()
	table.clear(tracked)
	table.clear(door_colors)
	target, target_token = nil, nil
	last_x, last_z = 0, 0
end

return {
	IsInside = is_inside,
	Read = Read,
	GetDanger = GetDanger,
	GetDirection = GetDirection,
	Reset = Reset,
}
