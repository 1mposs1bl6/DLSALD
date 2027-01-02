const Types = require("@s/types")
const Manager = require("@s/core/manager")
const Tasks = require("@s/core/tasks")

const Config = require("@s/core/config")
const StateConfig = Config.State

const State = require("@s/state")
const Context = State.Context

const RunService = require("@s/services").RunService
const Items = require("@s/listeners/state").Items

const Field = require("@s/movement/field")
const Walk = require("@s/movement/walk")

const Farm = require("@s/tasks").Farm
const Mondo = require("@s/features/mondo")
const Kite = require("@s/features/kite")
const Materials = require("@s/features/materials").Run
const CollectLoot = require("@s/features/collect_loot")

const NAME = "Mondo Chick"

--it hits everything within 16 studs and jumps at whoever is closer than 20. Bees only fight while we're within 60
const RANGE: Types.KiteRange = { Safe = 32, Max = 52 }
const DEFAULT_SPEED = 20

const PLAN_INTERVAL = 0.1
const CHECK_INTERVAL = 0.5
const OUTSIDE_TIME = 1.5

const CORNER_OFFSET = 8

--it can fall off the mountain
const FAR_RANGE = 80
const FAR_TIME = 15
const MOVED_TIME = 3

const LOOT_TIME = 25
const LOOT_WAIT = 5
const LOOT_DONE_WAIT = 2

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

const PREPARE: Types.Context = {
	SkipConvert = true,
	SkipStatus = true,
}

local status: string?

const function set_status(text: string)
	if text ~= status then
		status = text
		const console = assert(State.Console)
		console.Status(true, text)
	end
end

const function use_materials()
	const stingers = StateConfig.stingers and StateConfig.stingers_wl[NAME]
	const star_saw = StateConfig.starsaw and StateConfig.starsaw_wl[NAME]

	if stingers or star_saw then
		Materials(nil, { Skip = true, Stingers = stingers, StarSaw = star_saw })
	end
end

const function get_root(mondo: Model): BasePart?
	const root = mondo:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

--- The corner of the field which is the farthest away from it, the middle is where it spawns
const function get_arrival(mondo: Model): Vector3?
	const center, size, root = State.FieldPosition, State.FieldSize, get_root(mondo)
	if not center or not size then
		return nil
	end

	const enemy = if root then root.Position else center
	const x, z = size.X / 2 - CORNER_OFFSET, size.Z / 2 - CORNER_OFFSET
	return Vector3.new(
		center.X + (if enemy.X > center.X then -x else x),
		center.Y,
		center.Z + (if enemy.Z > center.Z then -z else z)
	)
end

--- Returns true if we're in the field, otherwise it walks there
const function travel(mondo: Model, field: string): boolean
	if State.FieldName ~= field then
		Field.Set(field, true)
	end
	if Field.Find(State.Root.Position) == field then
		return true
	end

	--it can throw us out, there's no path from the air
	if Walk.WaitUntilLanded(State.Character, State.Humanoid) then
		set_status(`Going to {NAME} in {field}`)
		TRAVEL.Origin = get_arrival(mondo)
		Farm(TRAVEL)
	end
	return false
end

--- Stays away from it while the bees fight. Returns the field it moved to or nil
const function duel(mondo: Model, field: string): string?
	const tokens = assert(Items.Field[field])
	const center, size = assert(State.FieldPosition), assert(State.FieldSize)
	const area: Types.DodgeArea = { Center = center, HalfX = size.X / 2, HalfZ = size.Z / 2 }

	local goal: Vector3?
	local next_plan, next_check = 0, 0
	local outside_since: number?, moved_since: number?, far_since: number?
	local moved_to: string?

	Kite.Reset()

	while not Context.Cancelled and State.Humanoid.Health > 0 and Items.Mondo == mondo do
		--the default controls stop us every frame before this
		RunService.PreRender:Wait()
		const now = os.clock()
		const pos = State.Root.Position
		const root = get_root(mondo)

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
			if not State.Active or not StateConfig.autofarm or Mondo.GetGoal() ~= "Fight" then
				break
			end

			const humanoid = mondo:FindFirstChildOfClass("Humanoid")
			const health = if humanoid then math.ceil(humanoid.Health / math.max(1, humanoid.MaxHealth) * 10) * 10 else nil
			set_status(if health then `Fighting {NAME} in {field} ({health}% health left)` else `Fighting {NAME} in {field}`)
			use_materials()

			const new_field = if root then Field.Find(root.Position) else nil
			if new_field and new_field ~= field and Field.FieldNames[new_field] then
				const since = moved_since or now
				moved_since = since
				if now - since > MOVED_TIME then
					moved_to = new_field
					break
				end
			else
				moved_since = nil
			end

			if root and (root.Position - pos).Magnitude > FAR_RANGE then
				const since = far_since or now
				far_since = since
				if now - since > FAR_TIME then
					const console = assert(State.Console)
					console.Log(`{NAME} can't be reached from {field}, going back to farming`)
					Mondo.Ignore(mondo)
					break
				end
			else
				far_since = nil
			end
		end

		if now >= next_plan then
			next_plan = now + PLAN_INTERVAL

			if root then
				const humanoid = mondo:FindFirstChildOfClass("Humanoid")
				const monster = {
					Pos = root.Position,
					Velocity = root.AssemblyLinearVelocity,
					Speed = math.max(DEFAULT_SPEED, if humanoid then humanoid.WalkSpeed else 0),
				}
				goal = Kite.GetGoal(pos, State.Humanoid.WalkSpeed, monster, RANGE, area, tokens)
			else
				goal = nil
			end
		end

		const dx, dz = if goal then goal.X - pos.X else 0, if goal then goal.Z - pos.Z else 0
		const arrived = dx * dx + dz * dz < 1
		State.Humanoid:Move(if arrived then Vector3.zero else Vector3.new(dx, 0, dz).Unit, false)
	end

	State.Humanoid:Move(Vector3.zero, false)
	return moved_to
end

const function fight(mondo: Model)
	const console = assert(State.Console)
	local field = Mondo.FIELD
	local fight_start: number?

	while
		RunService.Heartbeat:Wait()
		and not Context.Cancelled
		and State.Humanoid.Health > 0
		and Mondo.GetGoal() == "Fight"
		and Items.Mondo == mondo
	do
		if travel(mondo, field) then
			fight_start = fight_start or os.clock()
			field = duel(mondo, field) or field
		end
	end

	if State.Humanoid.Health <= 0 then
		if Items.Mondo == mondo and Mondo.Died(mondo) then
			console.Warn(`Defeated too often by {NAME}, skipping this one`)
		end
		return
	elseif Items.Mondo == mondo or not fight_start then
		return
	end

	const time_left = Mondo.GetTimeLeft()
	if time_left and time_left < 3 then
		console.Log(`{NAME} got away`)
		return
	end
	console.Log(`{NAME} defeated after {math.ceil(os.clock() - fight_start)} seconds`)

	if StateConfig.mondo_loot and not Context.Cancelled then
		set_status(`Collecting loot from {NAME}`)
		CollectLoot(field, LOOT_TIME, LOOT_WAIT, true, LOOT_DONE_WAIT)
	end
end

const function prepare()
	Field.Set(Mondo.FIELD, true)
	set_status(`Waiting for {NAME} in {Mondo.FIELD}`)

	while
		RunService.Heartbeat:Wait()
		and not Context.Cancelled
		and State.Humanoid.Health > 0
		and Mondo.GetGoal() == "Prepare"
	do
		Farm(PREPARE)
	end
end

Manager.Add("mondo", function()
	const goal = Mondo.GetGoal()
	const mondo = Items.Mondo
	status = nil

	if goal == "Fight" and mondo then
		fight(mondo)
		return false
	elseif goal == "Prepare" then
		prepare()
		return false
	end
	return true
end)

const function toggle()
	Manager.EnabledTasks.mondo = StateConfig.mondo or nil

	const t1 = State.Task1
	if not StateConfig.mondo and t1 and t1.Name == "mondo" then
		Context.Cancelled = true
	end
end

toggle()
Config.OnChange("mondo", toggle)

--notices when it's time to go, even if it appeared long ago or isn't there yet
Tasks.Add("mondo", function()
	while true do
		Mondo.Refresh()
		task.wait(1)
	end
end)
return nil
