const Types = require("@s/types")
const Manager = require("@s/core/manager")
const Config = require("@s/core/config")
const StateConfig = Config.State

const State = require("@s/state")
const Context = State.Context
const Items = require("@s/listeners/state").Items

const Services = require("@s/services")
const RunService = Services.RunService
const WaitWhile = Services.WaitWhile

const Field = require("@s/movement/field")
const Farm = require("@s/tasks").Farm
const HorizontalDistanceSquared = require("@s/movement/walk").HorizontalDistanceSquared

const RoboParty = require("@s/features/robo_party")
const Dodge = require("@s/features/dodge")
const UseMaterials = require("@s/features/duel").UseMaterials

const NAME = "Robo Party"

-- stylua: ignore
const DANGER: { read [string]: { Radius: number, Damage: number }? } = {
	["Party Cogmower"] = { Radius = 7, Damage = 50 },
	["Party Cogturret"] = { Radius = 6, Damage = 34 },
	["Party Mechsquito"] = { Radius = 4, Damage = 25 },
	["Party Mega Mechsquito"] = { Radius = 6, Damage = 40 },
}
const SAW = { Radius = 6, Damage = 40 }
const SAW_TIME = 1.2
const MARGIN = 4
const LOOK_AHEAD = 1

--bees only fight while we're within 28 studs
const STAND_RANGE = 14
const TOKEN_RANGE = 22
const ORBIT = math.rad(35)
const CURRENT_BONUS = 10

const PLAN_INTERVAL = 0.1
const CHECK_INTERVAL = 0.5
const OUTSIDE_TIME = 1.5

const STUCK_TIME = 40
const IGNORE_TIME = 60
const DEATH_IGNORE_TIME = 30

const TRAVEL: Types.Context = {
	NoFarm = true,
	IgnoreTokenLink = true,
	IgnorePrioBuff = true,

	SkipFlower = true,
	SkipMask = true,
	SkipMats = true,
	SkipConvert = true,
	SkipSprinklers = true,
	SkipStatus = true,
}

const saws: { [Instance]: { Pos: Vector3, Time: number, Velocity: Vector3 } } = {}

const function set_status(text: string)
	const console = assert(State.Console)
	const left = RoboParty.GetLeft()
	console.Status(true, `{NAME}: {text}{if left then `, {left} robots left` else ""}`)
end

--- The red cogs of turrets fly straight through the field
const function add_saws(zones: { Types.DangerZone }, now: number)
	for part in saws do
		if not part.Parent then
			saws[part] = nil
		end
	end

	for _, part in workspace:GetChildren() do
		if part.Name ~= "CogSaw" or not part:IsA("BasePart") then
			continue
		end

		const pos = part.Position
		const last = saws[part]
		local velocity = Vector3.zero
		if last then
			velocity = if now > last.Time then (pos - last.Pos) / (now - last.Time) else last.Velocity
		end

		saws[part] = { Pos = pos, Time = now, Velocity = velocity }
		Dodge.AddZone(zones, pos, pos.X + velocity.X * SAW_TIME, pos.Z + velocity.Z * SAW_TIME, SAW, MARGIN)
	end
end

const function add_robot(zones: { Types.DangerZone }, robot: any)
	const entity = robot.Entity
	const pos = entity.Pos
	const kind = DANGER[robot.Name]
	if not kind then
		return
	end

	const goal = if entity.Moving then entity.PosNext else nil
	local x, z = pos.X, pos.Z
	if goal then
		const dx, dz = goal.X - x, goal.Z - z
		const distance = math.sqrt(dx * dx + dz * dz)
		if distance > 0.1 then
			const length = math.min(distance, (entity.Movespeed or 0) * LOOK_AHEAD)
			x += dx / distance * length
			z += dz / distance * length
		end
	end
	Dodge.AddZone(zones, pos, x, z, kind, MARGIN)
end

const function fight(field: string)
	const tokens = assert(Items.Field[field])
	const center, size = assert(State.FieldPosition), assert(State.FieldSize)
	const area: Types.DodgeArea = { Center = center, HalfX = size.X / 2, HalfZ = size.Z / 2 }

	local target: Types.MowerEntity?
	local direction = Vector3.zero
	local next_plan, next_check = 0, 0
	local outside_since: number?

	local last_count = math.huge
	local last_kill = os.clock()
	Dodge.Reset()

	while not Context.Cancelled and State.Humanoid.Health > 0 and RoboParty.IsRunning() do
		--the default controls stop us every frame before this
		RunService.PreRender:Wait()
		const now = os.clock()
		const pos = State.Root.Position

		if Field.Find(pos) == field then
			outside_since = nil
		else
			const since = outside_since or now
			outside_since = since
			if now - since > OUTSIDE_TIME then
				break
			end
		end

		if now >= next_check then
			next_check = now + CHECK_INTERVAL
			if not State.Active or not StateConfig.autofarm then
				break
			end
			UseMaterials(NAME)
		end

		if now >= next_plan then
			next_plan = now + PLAN_INTERVAL

			const zones: { Types.DangerZone } = {}
			local goal: Vector3?
			local best_score = math.huge
			local count = 0

			for _, robot in RoboParty.GetRobots() do
				if robot.Field ~= field then
					continue
				end
				add_robot(zones, robot)

				if RoboParty.IsWanted(robot) then
					local score = math.sqrt(HorizontalDistanceSquared(robot.Entity.Pos, pos))
					if robot.Entity == target then
						score -= CURRENT_BONUS
					end

					count += 1
					if score < best_score then
						best_score = score
						goal = robot.Entity.Pos
						target = robot.Entity
					end
				end
			end

			if not goal then
				break
			elseif count < last_count then
				last_count = count
				last_kill = now
				set_status(`killing {count} in {field}`)
			elseif now - last_kill > STUCK_TIME then
				RoboParty.IgnoreField(field, IGNORE_TIME)
				break
			end
			add_saws(zones, now)

			const enemy = goal
			const speed = State.Humanoid.WalkSpeed
			const token = Dodge.FindToken(tokens, pos, speed, zones, TOKEN_RANGE, function(spot)
				return HorizontalDistanceSquared(spot, enemy) < TOKEN_RANGE * TOKEN_RANGE
			end)

			if not token then
				const angle = math.atan2(pos.Z - enemy.Z, pos.X - enemy.X) + ORBIT
				goal = Vector3.new(
					math.clamp(enemy.X + math.cos(angle) * STAND_RANGE, center.X - area.HalfX, center.X + area.HalfX),
					pos.Y,
					math.clamp(enemy.Z + math.sin(angle) * STAND_RANGE, center.Z - area.HalfZ, center.Z + area.HalfZ)
				)
			end
			direction = Dodge.Steer(pos, token or goal, speed, zones, area) or Vector3.zero
		end

		State.Humanoid:Move(direction, false)
	end

	State.Humanoid:Move(Vector3.zero, false)
	if State.Humanoid.Health <= 0 then
		RoboParty.IgnoreField(field, DEATH_IGNORE_TIME)
	end
end

Manager.Add("roboparty", function()
	if not RoboParty.IsRunning() then
		return true
	end

	const field = RoboParty.GetField(RoboParty.GetRobots())
	if not field then
		WaitWhile(function()
			return not Context.Cancelled and RoboParty.IsStarting() and #RoboParty.GetRobots() == 0
		end, 1)
		return RoboParty.GetField(RoboParty.GetRobots()) == nil
	end

	if State.FieldName ~= field then
		Field.Set(field, true)
	end
	if Field.Find(State.Root.Position) ~= field then
		set_status(`going to {field}`)
		Farm(TRAVEL)
		return false
	end

	fight(field)
	return false
end)

const function refresh()
	Manager.Cancel("roboparty", StateConfig.roboparty, State.Task1, "Cancelled", true)
	RoboParty.Refresh()
end

refresh()
Config.OnChange("roboparty", refresh)
return nil
