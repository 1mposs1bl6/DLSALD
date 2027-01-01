--- Walking around in a field without touching what hurts
const Types = require("@s/types")
const TokensIdMap = require("@s/listeners/state").Items.TokensIdMap

const DIRECTIONS = 16
const OUTSIDE_COST = 20
const BLOCKED = 200

--- Something that hurts between two points
export type DangerZone = {
	read AX: number,
	read AZ: number,
	read BX: number,
	read BZ: number,
	read Radius: number,
	read Margin: number,
	read Damage: number,
}

export type DodgeArea = {
	read Center: Vector3,
	read HalfX: number,
	read HalfZ: number,
}

local last_x, last_z = 0, 0

const function AddZone(
	zones: { DangerZone },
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

--- 0 if it's safe there
const function GetDanger(x: number, z: number, zones: { DangerZone }): number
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

--- The closest token which is safe and still there when we arrive
const function FindToken(
	tokens: Types.FieldBucket,
	pos: Vector3,
	speed: number,
	zones: { DangerZone },
	range: number,
	is_allowed: (Vector3) -> boolean
): (Vector3?, number?)
	const now = os.clock()
	local best: Vector3?, best_id: number?
	local best_distance = range

	for _, bucket in { tokens.PriorityToken, tokens.BuffToken, tokens.TokenLink, tokens.Token, tokens.TreatToken } :: any do
		for id, entry in bucket do
			const spot: Vector3 = if typeof(entry) == "Vector3" then entry else entry.Pos
			const dx, dz = spot.X - pos.X, spot.Z - pos.Z
			const distance = math.sqrt(dx * dx + dz * dz)
			const token = TokensIdMap[id]

			if
				distance < best_distance
				and math.abs(spot.Y - pos.Y) < 8
				and is_allowed(spot)
				and not (token and token.End - now < distance / speed)
				and GetDanger(spot.X, spot.Z, zones) == 0
			then
				best, best_id, best_distance = spot, id, distance
			end
		end
	end

	return best, best_id
end

--- Which way to walk to get to `goal` without getting hurt, nil to stand still
const function Steer(pos: Vector3, goal: Vector3, speed: number, zones: { DangerZone }, area: DodgeArea): Vector3?
	const center, half_x, half_z = area.Center, area.HalfX, area.HalfZ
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
	last_x, last_z = 0, 0
end

return {
	BLOCKED = BLOCKED,

	AddZone = AddZone,
	GetDanger = GetDanger,
	FindToken = FindToken,
	Steer = Steer,
	Reset = Reset,
}
