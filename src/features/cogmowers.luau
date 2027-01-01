--- Kills the Cogmowers of a round before farming
const Types = require("@s/types")
const Items = require("@s/listeners/state").Items
const Mobs = Items.Mob

const State = require("@s/state")
const Context = State.Context
const StateConfig = require("@s/core/config").State

const Services = require("@s/services")
const Player = Services.LocalPlayer
const RunService = Services.RunService

const Remotes = require("@s/remotes")
const Farm = require("@s/tasks").Farm

const Field = require("@s/movement/field")
const FieldNames = Field.FieldNames
const HorizontalDistanceSquared = require("@s/movement/walk").HorizontalDistanceSquared

const RBC = require("@s/features/rbc")
const Dodge = require("@s/features/dodge")
const Materials = require("@s/features/materials")
const CollectLoot = require("@s/features/collect_loot")

--they hit in front of them, and deal at least 50 damage
const MOWER = { Radius = 7, Damage = 50 }
const MARGIN = 4
const LOOK_AHEAD = 1

--bees only fight while we're within 28 studs
const STAND_RANGE = 14
const TOKEN_RANGE = 22
--walking around them keeps us on fresh flowers
const ORBIT = math.rad(35)
const CURRENT_BONUS = 10

const PLAN_INTERVAL = 0.05
const CHECK_INTERVAL = 0.25
const OUTSIDE_TIME = 1.5

--another player's or too strong if none of them dies in this time
const STUCK_TIME = 90
const IGNORE_TIME = 60

const GOLD_TIME = 90
const GOLD_LOOT_TIME = 10

const PATROL_WAIT = 2
const PATROL_COOLDOWN = 30

--where the ones from rounds 10 and 20 can be, they don't follow us
-- stylua: ignore
const PATROL_FIELDS = {
	"Pineapple Patch", "Bamboo Field", "Clover Field",
	"Dandelion Field", "Sunflower Field", "Strawberry Field",
	"Cactus Field", "Pumpkin Patch", "Pine Tree Forest",
	"Rose Field",
}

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

type Mower = {
	read Entity: Types.MowerEntity,
	read Gold: boolean,
	read Party: boolean,
	read Field: string?,
}

--- What to kill in this round
type Wanted = { Normal: number, Gold: boolean }

local init: any

local round = 0
local gold_since: number?
local patrol_after = 0
const visited: { [string]: boolean? } = {}
const ignored: { [string]: number? } = {}
const fights: { [string]: { Start: number, Left: number } } = {}

const function reset(new_round: number)
	round = new_round
	gold_since = nil
	patrol_after = 0
	table.clear(visited)
	table.clear(ignored)
	table.clear(fights)
end

--- True if it belongs to someone else who is doing the challenge
const function is_foreign(pos: Vector3): boolean
	local owner: string?
	local best = 144

	for instance in Mobs do
		if not string.find(instance.Name, "Cogmower", 1, true) then
			continue
		end

		const root = instance:FindFirstChild("HumanoidRootPart")
		const target = instance:FindFirstChild("Target")
		if root and root:IsA("BasePart") and target and target:IsA("ObjectValue") and target.Value then
			const distance = HorizontalDistanceSquared(root.Position, pos)
			if distance < best then
				best = distance
				owner = target.Value.Name
			end
		end
	end
	return owner ~= nil and owner ~= Player.Name
end

--- The ones the game draws for us
const function get_instances(): unknown
	if not init then
		const module = Remotes.LocalAnimation:FindFirstChild("LocalCogmowers")
		if not module then
			return nil
		end
		init = (require :: any)(module).Init
	end
	--the game replaces this list when one of them dies
	return debug.getupvalue(init, 1)
end

const function read_mowers(): { Mower }
	const mowers: { Mower } = {}
	const list = get_instances()

	if type(list) == "table" then
		for _, instance in list :: { Types.MowerInstance } do
			const entity = instance.Entity
			if entity and entity.Alive and not is_foreign(entity.Pos) then
				const name = instance.Model.Name
				table.insert(mowers, {
					Entity = entity,
					Gold = string.find(name, "Gold", 1, true) ~= nil,
					Party = string.find(name, "Party", 1, true) ~= nil,
					Field = Field.Find(entity.Pos),
				})
			end
		end
	end
	return mowers
end

const function get_wanted(challenge: Types.RBCChallenge, progress: { [number]: { number } }): Wanted?
	const quest = challenge.ActiveQuest
	local normal = 0
	local gold = StateConfig.rbc_gold_cog
		and challenge.Round <= StateConfig.rbc_gold_cog_max
		and not (gold_since and os.clock() - gold_since > GOLD_TIME)

	for i, v in if quest then quest.Tasks else {} do
		const done = if progress[i] then progress[i][1] else 0
		if v.Type ~= "Defeat Monsters" or done >= 1 then
			continue
		end

		if v.MonsterType == "Cogmower" then
			normal += math.max(1, math.ceil((v.Amount or 1) * (1 - done) - 0.001))
		elseif v.MonsterType == "Golden Cogmower" then
			gold = true
		end
	end

	return if normal > 0 or gold then { Normal = normal, Gold = gold } else nil
end

const function is_wanted(mower: Mower, wanted: Wanted): boolean
	return if mower.Gold then wanted.Gold else wanted.Normal > 0 and not mower.Party
end

--- The closest one we can go to, those in our field first
const function find_target(mowers: { Mower }, wanted: Wanted): Mower?
	const now = os.clock()
	const pos = State.Root.Position
	const current = Field.Find(pos)

	local best: Mower?
	local best_score = math.huge

	for _, mower in mowers do
		const field = mower.Field
		if not field or not FieldNames[field] or now < (ignored[field] or 0) or not is_wanted(mower, wanted) then
			continue
		end

		local score = HorizontalDistanceSquared(mower.Entity.Pos, pos)
		if field ~= current then
			score += 1e9
		end
		if score < best_score then
			best = mower
			best_score = score
		end
	end
	return best
end

--- The closest field we haven't looked at yet, in case the game only shows the ones near us
const function get_patrol_field(): string?
	if os.clock() < patrol_after then
		return nil
	end

	const pos = State.Root.Position
	local best: string?
	local best_distance = math.huge

	for _, name in PATROL_FIELDS do
		if FieldNames[name] and not visited[name] then
			const distance = HorizontalDistanceSquared((workspace.FlowerZones :: any)[name].Position, pos)
			if distance < best_distance then
				best = name
				best_distance = distance
			end
		end
	end

	if not best then
		table.clear(visited)
		patrol_after = os.clock() + PATROL_COOLDOWN
	end
	return best
end

const function set_status(text: string)
	const console = assert(State.Console)
	console.Status(true, `RBC round {round}: {text}`)
end

--- Returns true if we're in the field, otherwise it walks there
const function travel(field: string): boolean
	if State.FieldName ~= field then
		Field.Set(field, true)
	end
	if Field.Find(State.Root.Position) == field then
		return true
	end

	set_status(`going to {field} for Cogmowers`)
	Farm(TRAVEL)
	return false
end

const function add_zones(mowers: { Mower }): { Types.DangerZone }
	const zones: { Types.DangerZone } = {}

	for _, mower in mowers do
		const entity = mower.Entity
		const pos = entity.Pos
		const goal = if entity.Moving then entity.PosNext else nil
		local x, z = pos.X, pos.Z

		if goal then
			const dx, dz = goal.X - x, goal.Z - z
			const distance = math.sqrt(dx * dx + dz * dz)
			if distance > 0.1 then
				const length = math.min(distance, entity.Movespeed * LOOK_AHEAD)
				x += dx / distance * length
				z += dz / distance * length
			end
		end
		Dodge.AddZone(zones, pos, x, z, MOWER, MARGIN)
	end
	return zones
end

--- Counts as stuck if none of them dies for too long
const function is_stuck(field: string, left: number, now: number): boolean
	const last = fights[field]
	if not last or last.Left ~= left then
		fights[field] = { Start = now, Left = left }
		return false
	elseif now - last.Start < STUCK_TIME then
		return false
	end

	fights[field] = nil
	ignored[field] = now + IGNORE_TIME
	return true
end

const function fight(field: string, first: Wanted)
	const tokens = assert(Items.Field[field])
	const center, size = assert(State.FieldPosition), assert(State.FieldSize)
	const area: Types.DodgeArea = { Center = center, HalfX = size.X / 2, HalfZ = size.Z / 2 }

	local wanted = first
	local target: Types.MowerEntity?
	local direction = Vector3.zero
	local next_plan, next_check = 0, 0
	local outside_since: number?
	local had_gold = false

	Dodge.Reset()

	while not Context.Cancelled and not RBC.State.Phase and State.Humanoid.Health > 0 do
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

			const data = Remotes.Cache()
			const challenge = RBC.GetChallenge(data)
			if not State.Active or not StateConfig.autofarm or not StateConfig.rbc_enabled then
				break
			elseif not challenge or not RBC.IsRunning(challenge) or challenge.Round ~= round then
				break
			end

			const quest = challenge.ActiveQuest
			const progress = if quest then Remotes.QuestProgress(quest.Tasks, data) else {}
			const new = get_wanted(challenge, progress)
			if not new or RBC.IsComplete(quest, progress) or is_stuck(field, new.Normal, now) then
				break
			end

			wanted = new
			Materials.RunRBC(round, data)
			set_status(
				if wanted.Normal > 0
					then `killing Cogmowers in {field} ({wanted.Normal} left)`
					else `killing a Golden Cogmower in {field}`
			)
		end

		if now >= next_plan then
			next_plan = now + PLAN_INTERVAL

			const here: { Mower } = {}
			local goal: Vector3?
			local best_score = math.huge
			local gold = false

			for _, mower in read_mowers() do
				if mower.Field ~= field then
					continue
				end
				table.insert(here, mower)

				if is_wanted(mower, wanted) then
					local score = math.sqrt(HorizontalDistanceSquared(mower.Entity.Pos, pos))
					if mower.Entity == target then
						score -= CURRENT_BONUS
					end

					gold = gold or mower.Gold
					if score < best_score then
						best_score = score
						goal = mower.Entity.Pos
						target = mower.Entity
					end
				end
			end

			if had_gold and not gold and wanted.Gold then
				State.Humanoid:Move(Vector3.zero, false)
				CollectLoot(field, GOLD_LOOT_TIME, 3, nil, 1.5)
				break
			end
			had_gold = gold

			if not goal then
				break
			end

			const enemy = goal
			const zones = add_zones(here)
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
end

--- Goes to the Cogmowers this round needs and kills them.
--- Returns false if there's nothing to do, so the round can be farmed
const function Hunt(challenge: Types.RBCChallenge, progress: { [number]: { number } }): boolean
	if challenge.Round ~= round then
		reset(challenge.Round)
	end

	const wanted = get_wanted(challenge, progress)
	if not wanted then
		return false
	end

	const target = find_target(read_mowers(), wanted)
	if target then
		const field = assert(target.Field)
		if target.Gold and not gold_since then
			gold_since = os.clock()
		end

		if travel(field) then
			fight(field, wanted)
		end
		return true
	end

	const field = if wanted.Normal > 0 then get_patrol_field() else nil
	if not field then
		return false
	end

	if travel(field) then
		set_status(`looking for Cogmowers in {field}`)
		const mowers_before = #read_mowers()
		Services.WaitWhile(function()
			return not Context.Cancelled and #read_mowers() == mowers_before
		end, PATROL_WAIT)
		visited[field] = true
	end
	return true
end

return {
	Hunt = Hunt,
	GetWanted = get_wanted,
}
