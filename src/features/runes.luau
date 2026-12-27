const Types = require("@s/types")
const State = require("@s/state")
const Context = State.Context
const StateConfig = require("@s/core/config").State

const Services = require("@s/services")
const Player = Services.LocalPlayer
const WaitWhile = Services.WaitWhile

const Remotes = require("@s/remotes")
const Field = require("@s/movement/field")
const Movement = require("@s/movement")
const GetPath = require("@s/movement/pathfinding").GetPath
const WalkTo = require("@s/movement/walk").WalkTo

--the only button text which starts an anomaly
--others mean it's on cooldown, has no matching hive combo, or that pressing would change its shape
const READY_TEXT = "Activate the Rune"

--the game allows 14 studs
const REACH = 13
const CHECK_INTERVAL = 5
const PRESS_RETRY = 120
const PATH_RETRY = 600

const ANOMALY_FIELDS: { [string]: boolean? } = {
	["Sunflower Field"] = true,
	["Rose Field"] = true,
	["Bamboo Field"] = true,
}

local next_check = 0
const retries: { [string]: number? } = {}

const function is_ready(rune: Model): boolean
	return Remotes.Button("Runes", true, Player, rune) == READY_TEXT
end

const function get_position(rune: Model): Vector3
	const base = rune.PrimaryPart or rune:FindFirstChild("Base")
	return if base and base:IsA("BasePart") then base.Position else rune:GetPivot().Position
end

const function in_reach(pos: Vector3): boolean
	const offset = pos - State.Root.Position
	return math.abs(offset.Y) <= REACH and offset.X * offset.X + offset.Z * offset.Z <= REACH * REACH
end

--- Runes are on the walls around a field, so this is the closest spot inside of the field
const function get_stand(pos: Vector3): (Vector3?, string?)
	local stand: Vector3?, name: string?
	local best = math.huge

	for _, field in Field.FieldSearch do
		if not ANOMALY_FIELDS[field.name] then
			continue
		end

		--the search area is a bit bigger than the field
		const min, max = field.min, field.max
		const spot = Vector3.new(
			math.clamp(pos.X, min.X + 8, max.X - 8),
			(min.Y + max.Y) / 2,
			math.clamp(pos.Z, min.Z + 8, max.Z - 8)
		)

		const distance = (Vector3.new(pos.X, spot.Y, pos.Z) - spot).Magnitude
		if distance < best then
			best = distance
			stand = spot
			name = field.name
		end
	end

	return stand, name
end

const function find_ready(): Model?
	const folder = workspace:FindFirstChild("PlayerRunes")
	if not folder then
		return nil
	end

	const now = os.clock()
	const root_pos = State.Root.Position
	local best: Model?
	local best_distance = math.huge

	for _, rune in folder:GetChildren() do
		if not rune:IsA("Model") or now < (retries[rune.Name] or 0) or not is_ready(rune) then
			continue
		end

		const distance = (get_position(rune) - root_pos).Magnitude
		if distance < best_distance then
			best = rune
			best_distance = distance
		end
	end

	return best
end

--- Walks to a rune which is ready and presses it. This never uses Rune Shards
--- Returns nil if no rune is ready
const function Activate(title: string): boolean?
	const now = os.clock()
	if not Remotes.HasRunes or now < next_check then
		return nil
	end
	next_check = now + CHECK_INTERVAL

	const rune = find_ready()
	if not rune then
		return nil
	end

	const console = assert(State.Console)
	const name = rune.Name
	const pos = get_position(rune)
	const stand, field = get_stand(pos)

	if not stand then
		retries[name] = now + PATH_RETRY
		return nil
	end

	if not Movement.GummyLeave() then
		return false
	end

	local path: Types.Path?
	if not in_reach(pos) and (State.Root.Position - stand).Magnitude > 9 then
		path = GetPath(State.Root.Position, stand, StateConfig.cannon, StateConfig.jump_shortcuts)

		--pathfinding without a route would reset the character
		if not path then
			console.Warn("No path to the rune in", field)
			retries[name] = now + PATH_RETRY
			return nil
		end
	end

	console.Status(true, "Going to the rune in", field, `({title})`)

	if path and not Movement.Move(stand, "Rune", path, true) then
		if not Context.Cancelled then
			retries[name] = os.clock() + PRESS_RETRY
		end
		return false
	end

	if not in_reach(pos) then
		WalkTo(State.Humanoid, State.Root, pos, REACH - 1)
	end

	if Context.Cancelled then
		return false
	end

	retries[name] = os.clock() + PRESS_RETRY
	if not in_reach(pos) then
		console.Warn("Couldn't reach the rune in", field)
		return false
	end

	--the hive combo could have changed on the way
	if not rune.Parent or not is_ready(rune) then
		return false
	end
	Remotes.Button("Runes", nil, Player, rune)

	const pressed = WaitWhile(function()
		return not Context.Cancelled and rune.Parent ~= nil and is_ready(rune)
	end, 4)

	if Context.Cancelled then
		return false
	elseif pressed then
		console.Log("Activated the rune in", field)
	else
		console.Warn("The rune in", field, "didn't react")
	end

	return pressed
end

return {
	Activate = Activate,
}
