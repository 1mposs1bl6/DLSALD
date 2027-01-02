const State = require("@s/state")
const Dodge = require("@s/features/dodge")
const ClampToField = require("@s/features/clamp_to_field")
const HorizontalDistanceSquared = require("@s/movement/walk").HorizontalDistanceSquared

--stops it from running between two brambles
const CURRENT_BONUS = 15

--used until its parts are loaded
const DEFAULT_RADIUS = 5
const MAX_RADIUS = 12
const MAX_THORNS = 20
const MEASURE_INTERVAL = 1

--thorns grow a lot for a moment, same numbers as in the game
const THORN_STRETCH = 3
const THORN_LENGTH = 7
const THORN_TIMES = { Warn = 0.5, Out = 0.1, Hold = 0.2, Back = 0.1 }

--how far to look ahead for waves and for brambles which move
const WAVE_AHEAD = 0.8
const MOVE_AHEAD = 0.6
const MOVING_SPEED = 1.5

const DAMAGE = 40
const PLAYER_RADIUS = 1

--distance to keep while collecting pollen
const KEEP_AWAY = 3
--pollen only counts if it's collected close to the bramble
const FARM_RANGE = 12

export type BrambleTarget = {
	read Model: Instance,
	read Pos: Vector3,
	read Name: string,
	read Radius: number,
	read Range: number,
}

type BrambleSize = {
	Radius: number,
	--- While the thorns are out
	Thorns: number,
	NextMeasure: number,
	Pos: Vector3,
	Time: number,
	VX: number,
	VZ: number,
}

type BrambleWave = {
	read Bramble: number?,
	read X: number,
	read Z: number,
	read DX: number,
	read DZ: number,
	read Dist: number,
	read Speed: number,
	read Start: number,
}

const sizes: { [Instance]: BrambleSize? } = {}

--all in server time
const waves: { [number]: BrambleWave? } = {}
const pulses: { [number]: { read Start: number, read End: number }? } = {}

const function get_number(instance: Instance, name: string): number?
	const value = instance:GetAttribute(name)
	return if type(value) == "number" then value else nil
end

const function get_position(model: Instance): Vector3?
	const top = model:FindFirstChild("Top")
	if top and top:IsA("BasePart") then
		return top.Position
	end

	const part = model:FindFirstChildWhichIsA("BasePart", true)
	return if part then part.Position else nil
end

--- How far its parts reach from the middle, normally and while the thorns are out
const function measure(model: Instance, center: Vector3): (number, number)
	const head = State.Root.Position.Y + 4
	local radius, thorns = 0, 0

	for _, part in model:GetDescendants() do
		if not part:IsA("BasePart") or type(part:GetAttribute("T")) ~= "number" then
			continue
		end

		const size, cframe = part.Size, part.CFrame
		const up = cframe.UpVector
		const x, z = cframe.Position.X - center.X, cframe.Position.Z - center.Z
		const distance = math.sqrt(x * x + z * z)

		if cframe.Position.Y - size.Magnitude / 2 > head then
			continue
		elseif typeof(part:GetAttribute("B")) == "Vector3" then
			--a thorn grows along its up vector
			const half = size.Y / 2
			const tip = math.max(size.Y * THORN_STRETCH, THORN_LENGTH) - half

			radius = math.max(radius, math.sqrt((x + up.X * half) ^ 2 + (z + up.Z * half) ^ 2))
			thorns = math.max(thorns, math.sqrt((x + up.X * tip) ^ 2 + (z + up.Z * tip) ^ 2))
		else
			const dx, dz = if distance > 0.1 then x / distance else 1, if distance > 0.1 then z / distance else 0
			const right, look = cframe.RightVector, cframe.LookVector

			const reach = math.abs(right.X * dx + right.Z * dz) * size.X
				+ math.abs(up.X * dx + up.Z * dz) * size.Y
				+ math.abs(look.X * dx + look.Z * dz) * size.Z
			radius = math.max(radius, distance + reach / 2)
		end
	end

	if radius == 0 then
		return DEFAULT_RADIUS, DEFAULT_RADIUS + THORN_LENGTH
	end

	radius = math.min(radius, MAX_RADIUS)
	return radius, math.clamp(thorns, radius, MAX_THORNS)
end

const function is_pulsing(model: Instance, now: number): boolean
	const id = get_number(model, "BrambleID")
	const pulse = if id then pulses[id] else nil
	return pulse ~= nil and now >= pulse.Start and now <= pulse.End
end

const function get_size(model: Instance, pos: Vector3, now: number): BrambleSize
	local size = sizes[model]
	if not size then
		size = {
			Radius = 0,
			Thorns = 0,
			NextMeasure = 0,
			Pos = pos,
			Time = now,
			VX = 0,
			VZ = 0,
		}
		sizes[model] = size
	end

	--the parts themselves get longer during a pulse
	if now >= size.NextMeasure and (size.Radius == 0 or not is_pulsing(model, now)) then
		size.NextMeasure = now + MEASURE_INTERVAL
		size.Radius, size.Thorns = measure(model, pos)
	end

	const elapsed = now - size.Time
	if elapsed >= 0.1 then
		size.VX = (pos.X - size.Pos.X) / elapsed
		size.VZ = (pos.Z - size.Pos.Z) / elapsed
		size.Pos = pos
		size.Time = now
	end
	return size
end

--- Finds the bramble to collect pollen at.
--- Tenacious ones heal the others and Writhing ones move, after that the closest to the Rosebud is the most dangerous
const function Find(folder: Instance, current: Instance?): BrambleTarget?
	const player_pos = State.Root.Position
	const rosebud = State.FieldPosition or player_pos
	const now = workspace:GetServerTimeNow()

	local best: BrambleTarget?
	local best_score = math.huge

	for _, model in folder:GetChildren() do
		const need = get_number(model, "Need")
		if model:GetAttribute("State") ~= "Up" or not need or need <= 0 then
			continue
		end

		const pos = get_position(model)
		if not pos then
			continue
		end

		local name = "Bramble"
		local score = 200

		if model:GetAttribute("Tenacious") == true then
			name = "Tenacious Bramble"
			score = 0
		elseif model:GetAttribute("Writhing") == true then
			name = "Writhing Bramble"
			score = 100
		end

		const left = 1 - math.clamp((get_number(model, "Meter") or 0) / need, 0, 1)
		score += left * 20
		score += math.sqrt(HorizontalDistanceSquared(pos, rosebud))
		score += math.sqrt(HorizontalDistanceSquared(pos, player_pos)) * 0.5

		if model == current then
			score -= CURRENT_BONUS
		end

		if score < best_score then
			const level = get_number(model, "Level")
			const radius = get_size(model, pos, now).Radius
			best_score = score
			best = {
				Model = model,
				Pos = pos,
				Name = if level then `{name} (lvl {level})` else name,
				Radius = radius,
				Range = math.max(FARM_RANGE, radius + KEEP_AWAY * 2),
			}
		end
	end

	return best
end

--- Everything which hurts right now or in a moment
const function GetZones(folder: Instance): { Dodge.DangerZone }
	const zones: { Dodge.DangerZone } = {}
	const now = workspace:GetServerTimeNow()
	const radius_by_id: { [number]: number } = {}

	for _, model in folder:GetChildren() do
		const pos = if model:GetAttribute("State") == "Up" then get_position(model) else nil
		if not pos or not get_number(model, "Need") then
			continue
		end

		const size = get_size(model, pos, now)
		const id = get_number(model, "BrambleID")
		if id then
			radius_by_id[id] = size.Radius
		end

		local to_x, to_z, margin = pos.X, pos.Z, 1
		if size.VX * size.VX + size.VZ * size.VZ > MOVING_SPEED * MOVING_SPEED then
			to_x += size.VX * MOVE_AHEAD
			to_z += size.VZ * MOVE_AHEAD
			margin = 3
		end

		const radius = if is_pulsing(model, now) then size.Thorns else size.Radius
		Dodge.AddZone(zones, pos, to_x, to_z, { Radius = radius + PLAYER_RADIUS, Damage = DAMAGE }, margin)
	end

	for id, wave in waves do
		const travelled = math.max(0, now - wave.Start) * wave.Speed
		if travelled >= wave.Dist then
			waves[id] = nil
			continue
		end

		const ahead = math.min(travelled + wave.Speed * WAVE_AHEAD, wave.Dist)
		const radius = if wave.Bramble then radius_by_id[wave.Bramble] else nil
		const from = Vector3.new(wave.X + wave.DX * travelled, 0, wave.Z + wave.DZ * travelled)

		Dodge.AddZone(
			zones,
			from,
			wave.X + wave.DX * ahead,
			wave.Z + wave.DZ * ahead,
			{ Radius = (radius or DEFAULT_RADIUS) + PLAYER_RADIUS, Damage = DAMAGE },
			2
		)
	end

	return zones
end

--- Brambles which stay in place, so that we walk around them
const function GetAvoid(folder: Instance): { [Vector3 | BasePart]: number }?
	const avoid: { [Vector3 | BasePart]: number } = {}
	const now = workspace:GetServerTimeNow()
	const ground = if State.FieldPosition then State.FieldPosition.Y else State.Root.Position.Y

	for _, model in folder:GetChildren() do
		const pos = if model:GetAttribute("State") == "Up" then get_position(model) else nil
		if not pos or not get_number(model, "Need") or model:GetAttribute("Writhing") == true then
			continue
		end

		const size = get_size(model, pos, now)
		if size.VX * size.VX + size.VZ * size.VZ <= MOVING_SPEED * MOVING_SPEED then
			avoid[Vector3.new(pos.X, ground, pos.Z)] = size.Radius + KEEP_AWAY
		end
	end

	return if next(avoid) then avoid else nil
end

--- Which way to walk to get away from what hurts but stay close to the target, nil to stand still
const function GetDirection(
	target: BrambleTarget?,
	pos: Vector3,
	speed: number,
	zones: { Dodge.DangerZone },
	center: Vector3,
	size: Vector3
): Vector3?
	local goal = pos
	if target then
		const x, z = pos.X - target.Pos.X, pos.Z - target.Pos.Z
		const distance = math.sqrt(x * x + z * z)
		const stand = target.Radius + KEEP_AWAY + 1

		if distance > 0.1 then
			goal = ClampToField(target.Pos + Vector3.new(x / distance, 0, z / distance) * stand)
		end
	end

	return Dodge.Steer(pos, goal, speed, zones, {
		Center = center,
		HalfX = size.X / 2,
		HalfZ = size.Z / 2,
	})
end

const function GetLevel(folder: Instance): number
	return get_number(folder, "RosebudLevel") or 1
end

const function Reset()
	table.clear(sizes)
	table.clear(waves)
	table.clear(pulses)
	Dodge.Reset()
end

const function add_wave(data: any)
	const from, dir = data.From, data.Dir
	if
		type(data.ID) ~= "number"
		or typeof(from) ~= "Vector3"
		or typeof(dir) ~= "Vector3"
		or type(data.Dist) ~= "number"
		or type(data.Speed) ~= "number"
		or type(data.Start) ~= "number"
	then
		return
	end

	const length = math.sqrt(dir.X * dir.X + dir.Z * dir.Z)
	if length < 0.01 then
		return
	end

	waves[data.ID] = {
		Bramble = if type(data.Bramble) == "number" then data.Bramble else nil,
		X = from.X,
		Z = from.Z,
		DX = dir.X / length,
		DZ = dir.Z / length,
		Dist = math.max(1, data.Dist),
		Speed = math.max(1, data.Speed),
		Start = data.Start,
	}
end

const function add_pulse(data: any)
	if type(data.Bramble) ~= "number" or type(data.Start) ~= "number" then
		return
	end

	local duration = 0
	for name, default in THORN_TIMES do
		const value = data[name]
		duration += if type(value) == "number" then math.max(0, value) else default
	end

	pulses[data.Bramble] = {
		Start = data.Start,
		End = data.Start + duration,
	}
end

const function OnEvent(data: any)
	if type(data) ~= "table" then
		return
	elseif data.Action == "Wave" then
		add_wave(data)
	elseif data.Action == "ThornPulse" then
		add_pulse(data)
	elseif data.Action == "Start" or data.Action == "End" then
		table.clear(waves)
		table.clear(pulses)
	end
end

return {
	Find = Find,
	GetZones = GetZones,
	GetAvoid = GetAvoid,
	GetDirection = GetDirection,
	GetLevel = GetLevel,
	Reset = Reset,
	OnEvent = OnEvent,
}
