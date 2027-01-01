const Types = require("@s/types")
const Items = require("@s/listeners/state").Items
const Mobs = Items.Mob
const AntFire = Items.AntFire
const Tokens = Items.Field.None
const TokensIdMap = Items.TokensIdMap

const Dodge = require("@s/features/dodge")
const AddZone = Dodge.AddZone
const GetDanger = Dodge.GetDanger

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

const TARGET_RANGE = 3
const TARGET_TIME = 3
const TOKEN_RANGE = 45
const WANDER_TRIES = 14
const EDGE = 2

type Tracked = { X: number, Z: number, VX: number, VZ: number, Time: number }

const tracked: { [Instance]: Tracked? } = setmetatable({}, { __mode = "k" }) :: any
const door_colors: { [Instance]: Color3? } = setmetatable({}, { __mode = "k" }) :: any

local target: Vector3?
local target_token: number?
local target_end = 0

const function get_zone(): BasePart
	return (workspace.FlowerZones :: any)[FIELD_NAME]
end

const function is_inside(pos: Vector3, padding: number?): boolean
	const zone = get_zone()
	const center, size = zone.Position, zone.Size
	const extra = padding or 0
	return math.abs(pos.X - center.X) <= size.X / 2 + extra
		and math.abs(pos.Z - center.Z) <= size.Z / 2 + extra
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

const function add_lanes(zones: { Types.DangerZone }, toy: Instance)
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
				AddZone(zones, from.WorldPosition, goal.X, goal.Z, MOWER, MOWER.Margin)
				break
			end
		end
	end
end

--- Returns everything that can hurt us near `pos`, and how many ants are alive
const function Read(toy: Instance, pos: Vector3): ({ Types.DangerZone }, number)
	const now = os.clock()
	const zones: { Types.DangerZone } = {}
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
			AddZone(zones, ant_pos, ant_pos.X + info.VX * ANT_LOOK_AHEAD, ant_pos.Z + info.VZ * ANT_LOOK_AHEAD,
				kind, ANT_MARGIN)
		end
	end

	for flower in AntFire do
		if flower:IsA("BasePart") then
			const fire_pos = flower.Position
			if math.abs(fire_pos.X - pos.X) < NEAR and math.abs(fire_pos.Z - pos.Z) < NEAR then
				AddZone(zones, fire_pos, fire_pos.X, fire_pos.Z, FIRE, FIRE.Margin)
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
			AddZone(zones, mower_pos, mower_pos.X + info.VX * MOWER_LOOK_AHEAD, mower_pos.Z + info.VZ * MOWER_LOOK_AHEAD,
				MOWER, MOWER.Margin)
		end
	end

	add_lanes(zones, toy)
	return zones, alive
end

--- A safe spot somewhere else in the field, flowers under us run out of pollen
const function find_flower(pos: Vector3, zones: { Types.DangerZone }): Vector3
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

const function get_target(pos: Vector3, speed: number, zones: { Types.DangerZone }): Vector3
	const now = os.clock()
	const old = target

	if old and now < target_end and not (target_token and not TokensIdMap[target_token]) then
		const dx, dz = old.X - pos.X, old.Z - pos.Z
		if dx * dx + dz * dz > TARGET_RANGE * TARGET_RANGE and GetDanger(old.X, old.Z, zones) < Dodge.BLOCKED then
			return old
		end
	end

	local new: Vector3?
	new, target_token = Dodge.FindToken(Tokens, pos, speed, zones, TOKEN_RANGE, is_inside)

	const result = new or find_flower(pos, zones)
	target = result
	target_end = now + TARGET_TIME
	return result
end

--- Which way to walk to collect pollen and tokens without getting hurt, nil to stand still
const function GetDirection(pos: Vector3, speed: number, zones: { Types.DangerZone }): Vector3?
	const zone = get_zone()
	const size = zone.Size

	return Dodge.Steer(pos, get_target(pos, speed, zones), speed, zones, {
		Center = zone.Position,
		HalfX = size.X / 2,
		HalfZ = size.Z / 2,
	})
end

const function Reset()
	table.clear(tracked)
	table.clear(door_colors)
	target, target_token = nil, nil
	Dodge.Reset()
end

return {
	IsInside = is_inside,
	Read = Read,
	GetDanger = GetDanger,
	GetDirection = GetDirection,
	Reset = Reset,
}
