--- Keeps away from one monster while the bees fight it
const Types = require("@s/types")
const StateConfig = require("@s/core/config").State

const State = require("@s/state")
const Context = State.Context
const RunService = require("@s/services").RunService

const Kite = require("@s/features/kite")
const Dodge = require("@s/features/dodge")
const Materials = require("@s/features/materials").Run

const PLAN_INTERVAL = 0.1
const CHECK_INTERVAL = 0.5
const OUTSIDE_TIME = 1.5
const ARRIVED = 1

--enough to know how long it would take
const RATE_TIME = 180

export type DuelOptions = {
	read Name: string,
	read Monster: Model,
	read Area: Types.DodgeArea,
	read Range: Types.KiteRange,
	--- It can be faster than what its humanoid says
	read Speed: number,
	read Tokens: Types.FieldBucket?,
	--- Gives up if the fight would take longer than this many seconds
	read MaxTime: number?,
	read Oil: boolean?,

	read IsInside: (Vector3) -> boolean,
	read IsActive: () -> boolean,
	read SetStatus: (string) -> (),
	--- Other things that hurt
	read GetZones: (() -> { Types.DangerZone })?,
}

export type DuelResult = "Gone" | "Outside" | "TooStrong" | "Stopped"

const function GetRoot(monster: Model): BasePart?
	const root = monster:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

--- Between 0 and 1, nil if the game doesn't tell
const function GetHealth(monster: Model): number?
	const humanoid = monster:FindFirstChildOfClass("Humanoid")
	return if humanoid then humanoid.Health / math.max(1, humanoid.MaxHealth) else nil
end

--- Uses the items which are allowed for this monster
const function UseMaterials(name: string, oil: boolean?)
	const stingers = StateConfig.stingers and StateConfig.stingers_wl[name]
	const star_saw = StateConfig.starsaw and StateConfig.starsaw_wl[name]

	if stingers or star_saw or oil then
		Materials(nil, { Skip = true, Stingers = stingers, StarSaw = star_saw, Oil = oil })
	end
end

const function is_gone(monster: Model): boolean
	return not monster:IsDescendantOf(workspace)
end

const function Run(options: DuelOptions): DuelResult
	const monster = options.Monster
	const area = options.Area

	local goal: Vector3?
	local direction = Vector3.zero
	local next_plan, next_check = 0, 0
	local outside_since: number?

	const started = os.clock()
	const first_health = GetHealth(monster)
	local result: DuelResult = "Stopped"

	Kite.Reset()
	Dodge.Reset()

	while not Context.Cancelled and State.Humanoid.Health > 0 do
		--the default controls stop us every frame before this
		RunService.PreRender:Wait()
		const now = os.clock()
		const pos = State.Root.Position

		if is_gone(monster) then
			result = "Gone"
			break
		end

		if options.IsInside(pos) then
			outside_since = nil
		else
			const since = outside_since or now
			outside_since = since
			if now - since > OUTSIDE_TIME then
				result = "Outside"
				break
			end
		end

		if now >= next_check then
			next_check = now + CHECK_INTERVAL
			if not State.Active or not StateConfig.autofarm or not options.IsActive() then
				break
			end

			const health = GetHealth(monster)
			options.SetStatus(
				if health
					then `Fighting {options.Name} ({math.ceil(health * 100)}% health left)`
					else `Fighting {options.Name}`
			)
			UseMaterials(options.Name, options.Oil)

			const elapsed = now - started
			if options.MaxTime and health and first_health and elapsed > RATE_TIME then
				const rate = (first_health - health) / elapsed
				if rate <= 0 or health / rate > options.MaxTime then
					result = "TooStrong"
					break
				end
			end
		end

		if now >= next_plan then
			next_plan = now + PLAN_INTERVAL
			const root = GetRoot(monster)
			const speed = State.Humanoid.WalkSpeed

			if root then
				const humanoid = monster:FindFirstChildOfClass("Humanoid")
				goal = Kite.GetGoal(pos, speed, {
					Pos = root.Position,
					Velocity = root.AssemblyLinearVelocity,
					Speed = math.max(options.Speed, if humanoid then humanoid.WalkSpeed else 0),
				}, options.Range, area, options.Tokens)
			else
				goal = nil
			end

			const zones = if options.GetZones then options.GetZones() else nil
			if zones and #zones > 0 then
				if root then
					const body = root.Position
					Dodge.AddZone(zones, body, body.X, body.Z, { Radius = options.Range.Safe * 0.6, Damage = 40 }, 6)
				end
				direction = Dodge.Steer(pos, goal or pos, speed, zones, area) or Vector3.zero
			elseif goal then
				const dx, dz = goal.X - pos.X, goal.Z - pos.Z
				direction = if dx * dx + dz * dz < ARRIVED then Vector3.zero else Vector3.new(dx, 0, dz).Unit
			else
				direction = Vector3.zero
			end
		end

		State.Humanoid:Move(direction, false)
	end

	State.Humanoid:Move(Vector3.zero, false)
	return result
end

return {
	GetRoot = GetRoot,
	GetHealth = GetHealth,
	UseMaterials = UseMaterials,
	Run = Run,
}
