const State = require("@s/state")
const Context = State.Context
const StateConfig = require("@s/core/config").State

const Services = require("@s/services")
const Player = Services.LocalPlayer
const RunService = Services.RunService
const WaitWhile = Services.WaitWhile

const Items = require("@s/listeners/state").Items
const Remotes = require("@s/remotes")
const Walk = require("@s/movement/walk")

const Duel = require("@s/features/duel")
const Loot = require("@s/features/loot")
const Bosses = require("@s/features/bosses")
const BossTask = require("@s/features/boss_task")

const BOSS = Bosses.TUNNEL_BEAR

--under the Instant Converter near Pineapple Patch, it drops from the ceiling once we're behind the white wall
const START = Vector3.new(284, 6, -46)
const INSIDE = Vector3.new(403, 6, -37)
const MAX_HEIGHT = 40

--touching it kills us, and its hitbox is wide. Bees stop fighting if we're farther away than 60
const NEAR = 32
const FAR = 44
const TOO_FAR = 54

const CHECK_INTERVAL = 0.5
const WALL_RANGE = 10
const CENTER_RANGE = 60
const MIN_OFFSET = 2

--the pad in the middle would take us out of the tunnel
const PAD_RANGE = 45
const PAD_OFFSET = 9

const LOOT_WAIT = 4
const LOOT_TIME = 25
const LOOT_STEP = 35

local died_at: Vector3?
local walked_from: Vector3?

const wall_params = RaycastParams.new()
wall_params.RespectCanCollide = true

const function is_in_tunnel(pos: Vector3): boolean
	return pos.Y < MAX_HEIGHT and pos.X > START.X - 15 and math.abs(pos.Z - INSIDE.Z) < CENTER_RANGE
end

const function get_pad(): BasePart?
	const toy = workspace.Toys:FindFirstChild("Tunnel Portal")
	const platform = if toy then toy:FindFirstChild("Platform") else nil
	return if platform and platform:IsA("BasePart") then platform else nil
end

const function get_wall(pos: Vector3, direction: Vector3): number?
	const hit = workspace:Raycast(pos, direction, wall_params)
	return if hit then (hit.Position - pos).Magnitude else nil
end

--- How far we have to go sideways to stay in the middle, or next to the pad
const function get_side(pos: Vector3, pad: BasePart?): number
	const left = get_wall(pos, Vector3.new(0, 0, -CENTER_RANGE)) or CENTER_RANGE
	const right = get_wall(pos, Vector3.new(0, 0, CENTER_RANGE)) or CENTER_RANGE
	local target = if left == CENTER_RANGE or right == CENTER_RANGE then pos.Z else pos.Z + (right - left) / 2

	if pad and math.abs(pad.Position.X - pos.X) < PAD_RANGE then
		const half = pad.Size.Z / 2 + PAD_OFFSET
		if math.abs(target - pad.Position.Z) < half then
			const room_left = pos.Z - left < pad.Position.Z - half - 2
			target = pad.Position.Z + (if room_left then -half else half)
		end
	end
	return target - pos.Z
end

--- Walks backwards through the tunnel, as slow as it does
const function fight(monster: Model): boolean
	const pad = get_pad()
	local move_x, side = 0, 0
	local next_check = 0

	wall_params.ExcludeInstances = { State.Character, monster, workspace.Particles }
	died_at, walked_from = nil, State.Root.Position

	while not Context.Cancelled and State.Humanoid.Health > 0 do
		--the default controls stop us every frame before this
		RunService.PreRender:Wait()
		const now = os.clock()
		const pos = State.Root.Position

		if not monster:IsDescendantOf(workspace) then
			State.Humanoid:Move(Vector3.zero, false)
			return true
		elseif not is_in_tunnel(pos) then
			break
		end

		const root = Duel.GetRoot(monster)
		if root then
			died_at = root.Position
			const gap = pos.X - root.Position.X
			const away = if gap >= 0 then 1 else -1
			const distance = math.abs(gap)

			if distance < NEAR then
				move_x = away
			elseif distance > TOO_FAR then
				move_x = -away
			elseif move_x == away and distance > FAR or move_x == -away and distance < FAR then
				move_x = 0
			end
		end

		if now >= next_check then
			next_check = now + CHECK_INTERVAL
			if not State.Active or not StateConfig.autofarm or not Bosses.IsGoal(BOSS) then
				break
			end

			side = get_side(pos, pad)
			const health = Duel.GetHealth(monster)
			BossTask.SetStatus(
				if health
					then `Fighting {BOSS.Name} ({math.ceil(health * 100)}% health left)`
					else `Fighting {BOSS.Name}`
			)
			Duel.UseMaterials(BOSS.Name)
		end

		--there's nowhere left to go at the end
		const blocked = move_x ~= 0 and get_wall(pos, Vector3.new(move_x * WALL_RANGE, 0, 0)) ~= nil
		const x = if blocked then 0 else move_x
		const z = if math.abs(side) > MIN_OFFSET then math.sign(side) * (if x == 0 then 1 else 0.5) else 0
		side -= z * State.Humanoid.WalkSpeed / 60

		State.Humanoid:Move(if x == 0 and z == 0 then Vector3.zero else Vector3.new(x, 0, z).Unit, false)
	end

	State.Humanoid:Move(Vector3.zero, false)
	return false
end

--- There's no other way out of the tunnel
const function leave()
	const pad = get_pad()
	if not pad or not is_in_tunnel(State.Root.Position) then
		return
	end

	const toy = assert(pad.Parent)
	BossTask.SetStatus("Leaving the tunnel")
	if not Walk.WalkTo(State.Humanoid, State.Root, pad.Position, 3) then
		return
	end

	const function is_still_in(): boolean
		return not Context.Cancelled and is_in_tunnel(State.Root.Position)
	end

	if not WaitWhile(is_still_in, 1) and not Context.Cancelled then
		Remotes.Button("Toys", nil, Player, toy)
		WaitWhile(is_still_in, 3)
	end
end

--- Everything drops in a line along the tunnel
const function collect_loot()
	const from, to = died_at or State.Root.Position, State.Root.Position
	const origins: { Vector3 } = {}
	const direction = if to.X >= from.X then 1 else -1

	for i = -1, 4 do
		table.insert(origins, Vector3.new(from.X + direction * LOOT_STEP * i, to.Y, to.Z))
	end
	table.insert(origins, to)
	if walked_from then
		table.insert(origins, walked_from)
	end
	Loot("Pineapple Patch", LOOT_WAIT, LOOT_TIME, origins)
end

BossTask.Add(BOSS, {
	Travel = function()
		if not is_in_tunnel(State.Root.Position) and not BossTask.GoTo(BOSS, START) then
			return false
		elseif Items.TunnelBear or State.Root.Position.X >= INSIDE.X - 5 then
			return true
		end

		BossTask.SetStatus(`Waking up {BOSS.Name}`)
		return Walk.WalkTo(State.Humanoid, State.Root, INSIDE, 4)
	end,

	Fight = function(monster)
		const gone = fight(monster)
		if not gone and State.Humanoid.Health > 0 then
			leave()
		end
		return gone
	end,

	Loot = function()
		collect_loot()
		leave()
	end,

	GotAway = leave,
})
return nil
