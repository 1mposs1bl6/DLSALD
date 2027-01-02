const Types = require("@s/types")
const Items = require("@s/listeners/state").Items

const Duel = require("@s/features/duel")
const Loot = require("@s/features/loot")
const Bosses = require("@s/features/bosses")
const BossTask = require("@s/features/boss_task")

const BOSS = Bosses.KING_BEETLE

--the floor of the lair behind Blue Flower Field
const CENTER = Vector3.new(180, 2, 195)
const HALF_X, HALF_Z = 56, 43
const AREA: Types.DodgeArea = { Center = CENTER, HalfX = HALF_X, HalfZ = HALF_Z }

--next to where we come in, they appear as soon as we do
const ENTRANCE = Vector3.new(212, 2, 162)
const WALL = 8

--hits everything within 17 studs and jumps about 50 studs at whoever is closer than 28
const RANGE: Types.KiteRange = { Safe = 42, Max = 56 }
const SPEED = 20

const MAX_TIME = 1200

const LOOT_WAIT = 4
const LOOT_TIME = 25

const function is_inside(pos: Vector3): boolean
	return math.abs(pos.X - CENTER.X) <= HALF_X + WALL
		and math.abs(pos.Z - CENTER.Z) <= HALF_Z + WALL
		and math.abs(pos.Y - CENTER.Y) < 30
end

BossTask.Add(BOSS, {
	Travel = function()
		return BossTask.GoTo(BOSS, ENTRANCE)
	end,

	Fight = function(monster)
		const result = Duel.Run({
			Name = BOSS.Name,
			Monster = monster,
			Area = AREA,
			Range = RANGE,
			Speed = SPEED,
			Tokens = Items.Field.None,
			MaxTime = MAX_TIME,

			IsInside = is_inside,
			IsActive = function()
				return Bosses.IsGoal(BOSS)
			end,
			SetStatus = BossTask.SetStatus,
		})

		if result == "TooStrong" then
			BossTask.TooStrong(BOSS)
		end
		return result == "Gone"
	end,

	--it drops in a circle around the middle of the lair
	Loot = function()
		Loot("Blue Flower Field", LOOT_WAIT, LOOT_TIME, { CENTER })
	end,
})
return nil
