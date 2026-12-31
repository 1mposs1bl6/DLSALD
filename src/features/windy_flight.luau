--fields she can go to from each one, see https://bsswiki.org/wiki/Wild_Windy_Bee
const ROUTES: { [string]: { string }? } = {
	["Sunflower Field"] = { "Mushroom Field", "Dandelion Field", "Coconut Field", "Rose Field" },
	["Dandelion Field"] = { "Clover Field", "Rose Field", "Sunflower Field", "Blue Flower Field", "Mushroom Field" },
	["Mushroom Field"] = { "Sunflower Field", "Strawberry Field", "Coconut Field", "Spider Field", "Dandelion Field" },
	["Blue Flower Field"] = { "Bamboo Field", "Spider Field", "Coconut Field", "Clover Field" },
	["Clover Field"] = { "Dandelion Field", "Mushroom Field", "Blue Flower Field", "Bamboo Field" },
	["Spider Field"] = { "Dandelion Field", "Strawberry Field", "Bamboo Field", "Coconut Field" },
	["Strawberry Field"] = { "Sunflower Field", "Spider Field", "Cactus Field", "Rose Field", "Coconut Field" },
	["Bamboo Field"] = { "Spider Field", "Pineapple Patch", "Blue Flower Field", "Clover Field" },
	["Pineapple Patch"] = { "Mountain Top Field", "Clover Field" },
	["Cactus Field"] = { "Pumpkin Patch", "Pine Tree Forest", "Mountain Top Field", "Coconut Field" },
	["Pumpkin Patch"] = { "Cactus Field", "Pine Tree Forest", "Mountain Top Field" },
	["Pine Tree Forest"] = { "Cactus Field", "Pumpkin Patch", "Mountain Top Field", "Rose Field" },
	["Rose Field"] = { "Sunflower Field", "Dandelion Field", "Strawberry Field", "Coconut Field" },
	["Mountain Top Field"] = { "Pineapple Patch", "Coconut Field", "Pepper Patch", "Clover Field", "Rose Field" },
	["Coconut Field"] = { "Dandelion Field", "Sunflower Field", "Clover Field", "Pepper Patch", "Rose Field" },
	["Pepper Patch"] = { "Sunflower Field", "Rose Field", "Coconut Field", "Dandelion Field" },
}

const FIELDS: { string } = {}
for name in ROUTES do
	table.insert(FIELDS, name)
end

--the speed is measured over this time
const WINDOW = 0.5
const MIN_WINDOW = 0.25

--she also moves a bit while she hides or fights
const FLY_SPEED = 12
const FLY_DISTANCE = 15

--anything faster is a teleport
const MAX_STEP = 100

--how far her path can miss the middle of a field
const MAX_MISS = 70

--a fight in the field where she was flying to this long means that she stays there
const ARRIVE_TIME = 3

--she has to point at another field this many times in a row before we change our mind
const VOTES = 3

type Sample = {
	read Time: number,
	read Pos: Vector3,
}

const samples: { Sample } = {}
local rest_pos: Vector3?
local vote: string?
local votes = 0
local arrived: number?

const Flight = {
	--- Last field she stayed in
	Home = nil :: string?,
	--- Where she's flying to, nil if we don't know
	Next = nil :: string?,
	Flying = false,
	Speed = 0,
}

const function get_zone(name: string): BasePart?
	const zone = workspace.FlowerZones:FindFirstChild(name)
	return if zone and zone:IsA("BasePart") then zone else nil
end

const function is_above(pos: Vector3, name: string): boolean
	const zone = get_zone(name)
	if not zone then
		return false
	end

	const center, size = zone.Position, zone.Size
	return math.abs(pos.X - center.X) <= size.X / 2 + 5
		and math.abs(pos.Z - center.Z) <= size.Z / 2 + 5
		and pos.Y > center.Y - 10
		and pos.Y < center.Y + 100
end

--- `dx`, `dz`: direction, has to be a unit vector
const function get_closest(fields: { string }, pos: Vector3, dx: number, dz: number): string?
	local best: string?
	local best_miss = MAX_MISS

	for _, name in fields do
		const zone = get_zone(name)
		if not zone or name == Flight.Home then
			continue
		end

		const x, z = zone.Position.X - pos.X, zone.Position.Z - pos.Z
		const miss = math.abs(x * dz - z * dx)

		--she isn't going to fields which are behind her
		if x * dx + z * dz > 0 and miss < best_miss then
			best = name
			best_miss = miss
		end
	end
	return best
end

const function predict(pos: Vector3, dx: number, dz: number)
	--she could land anywhere in it, also behind the middle
	if Flight.Next and is_above(pos, Flight.Next) then
		return
	end

	const routes = if Flight.Home then ROUTES[Flight.Home] else nil
	local guess: string? = if routes then get_closest(routes, pos, dx, dz) else nil

	if not guess then
		guess = get_closest(FIELDS, pos, dx, dz)
	end

	if guess == vote then
		votes += 1
	else
		vote = guess
		votes = 1
	end

	if votes >= VOTES then
		Flight.Next = guess
	end
end

const function find_field(pos: Vector3): string?
	for _, name in FIELDS do
		if is_above(pos, name) then
			return name
		end
	end
	return nil
end

const function rest(pos: Vector3)
	rest_pos = pos
	arrived = nil
	vote = nil
	votes = 0

	Flight.Next = nil
	Flight.Flying = false
	Flight.Home = find_field(pos) or Flight.Home
end

const function Reset()
	table.clear(samples)
	rest_pos = nil
	arrived = nil
	vote = nil
	votes = 0

	Flight.Next = nil
	Flight.Flying = false
	Flight.Speed = 0
end

--- `fighting`: she isn't flying away as long as she's still above the same field
const function Update(pos: Vector3?, fighting: boolean)
	if not pos then
		Reset()
		return
	end

	const now = os.clock()
	const last = samples[#samples]
	if last and (pos - last.Pos).Magnitude > MAX_STEP then
		Reset()
	end

	table.insert(samples, { Time = now, Pos = pos })
	while now - samples[1].Time > WINDOW and #samples > 2 do
		table.remove(samples, 1)
	end

	const first = samples[1]
	const time = now - first.Time
	if time < MIN_WINDOW then
		return
	end

	const x, z = pos.X - first.Pos.X, pos.Z - first.Pos.Z
	const distance = math.sqrt(x * x + z * z)
	Flight.Speed = (pos - first.Pos).Magnitude / time

	if distance / time < FLY_SPEED then
		rest(pos)
		return
	end

	if fighting then
		if not Flight.Home then
			Flight.Home = find_field(pos)
		end

		if not Flight.Next or not is_above(pos, Flight.Next) then
			arrived = nil
		elseif not arrived then
			arrived = now
		elseif now - arrived > ARRIVE_TIME then
			rest(pos)
			return
		end
	end

	const start = rest_pos or first.Pos
	const home = Flight.Home

	Flight.Flying = Flight.Flying
		or (pos - start).Magnitude > FLY_DISTANCE and not (fighting and home and is_above(pos, home))

	if Flight.Flying then
		predict(pos, x / distance, z / distance)
	end
end

return {
	State = Flight,
	Update = Update,
	Reset = Reset,
}
