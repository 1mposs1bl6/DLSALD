const Types = require("@s/types")
const State = require("@s/state")
const StateConfig = require("@s/core/config").State
const Items = require("@s/listeners/state").Items

const Field = require("@s/movement/field")
const Walk = require("@s/movement/walk")
const Farm = require("@s/tasks").Farm

const Duel = require("@s/features/duel")
const Dodge = require("@s/features/dodge")
const Bosses = require("@s/features/bosses")
const BossTask = require("@s/features/boss_task")
const CollectLoot = require("@s/features/collect_loot")

const BOSS = Bosses.CRAB
const FIELD = "Coconut Field"

--its claws reach 25 studs
const RANGE: Types.KiteRange = { Safe = 38, Max = 56 }
const SPEED = 25

--it has 2 hours, but that's not worth it
const MAX_TIME = 1800

--circles of coconuts which fall on us, ours are green
const COCONUT_DAMAGE = 150
const MIN_COCONUT = 12
const COCONUT_MARGIN = 4

const LOOT_TIME = 40
const LOOT_WAIT = 5
const LOOT_DONE_WAIT = 3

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

const particles = workspace.Particles

const function get_zones(): { Types.DangerZone }
	const zones: { Types.DangerZone } = {}

	for _, disk in particles:GetChildren() do
		if disk.Name ~= "WarningDisk" or not disk:IsA("BasePart") or disk.Size.X < MIN_COCONUT then
			continue
		end

		const color = disk.Color
		if color.G > 0.8 and color.R < 0.7 then
			continue
		end

		const pos = disk.Position
		Dodge.AddZone(
			zones,
			pos,
			pos.X,
			pos.Z,
			{ Radius = disk.Size.X / 2, Damage = COCONUT_DAMAGE },
			COCONUT_MARGIN
		)
	end
	return zones
end

BossTask.Add(BOSS, {
	Travel = function()
		Field.Set(FIELD, true)
		if Field.Find(State.Root.Position) == FIELD then
			return true
		end

		if Walk.WaitUntilLanded(State.Character, State.Humanoid) then
			BossTask.SetStatus(`Going to {BOSS.Name}`)
			Farm(TRAVEL)
		end
		return Field.Find(State.Root.Position) == FIELD
	end,

	--leaving the field would heal it
	Fight = function(monster)
		const center, size = assert(State.FieldPosition), assert(State.FieldSize)
		const result = Duel.Run({
			Name = BOSS.Name,
			Monster = monster,
			Area = { Center = center, HalfX = size.X / 2, HalfZ = size.Z / 2 },
			Range = RANGE,
			Speed = SPEED,
			Tokens = Items.Field[FIELD],
			MaxTime = MAX_TIME,
			Oil = StateConfig.crab_oil,

			IsInside = function(pos)
				return Field.Find(pos) == FIELD
			end,
			IsActive = function()
				return Bosses.IsGoal(BOSS)
			end,
			SetStatus = BossTask.SetStatus,
			GetZones = get_zones,
		})

		if result == "TooStrong" then
			BossTask.TooStrong(BOSS)
		end
		return result == "Gone"
	end,

	Loot = function()
		CollectLoot(FIELD, LOOT_TIME, LOOT_WAIT, true, LOOT_DONE_WAIT)
	end,
})
return nil
