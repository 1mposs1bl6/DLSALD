const Types = require("@s/types")
const Manager = require("@s/core/manager")
const State = require("@s/state")
const Context = State.Context
const Items = require("@s/listeners/state").Items

const Field = require("@s/movement/field")
const Farm = require("@s/tasks").Farm

const Snowbear = require("@s/features/snowbear")
const Duel = require("@s/features/duel")
const CollectLoot = require("@s/features/collect_loot")

const NAME = "Snowbear"
const FIELD = Snowbear.FIELD

--it walks around and only hurts whoever it touches
const RANGE: Types.KiteRange = { Safe = 18, Max = 40 }
const SPEED = 16

const LOOT_TIME = 20
const LOOT_WAIT = 4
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

const function set_status(text: string)
	const console = assert(State.Console)
	console.Status(true, text)
end

Manager.Add("snowbear", function()
	const snowbear = Snowbear.Find()
	if not snowbear then
		return true
	end

	if State.FieldName ~= FIELD then
		Field.Set(FIELD, true)
	end
	if Field.Find(State.Root.Position) ~= FIELD then
		set_status(`Going to {NAME}`)
		Farm(TRAVEL)
		return false
	end

	const center, size = assert(State.FieldPosition), assert(State.FieldSize)
	const result = Duel.Run({
		Name = NAME,
		Monster = snowbear,
		Area = { Center = center, HalfX = size.X / 2, HalfZ = size.Z / 2 },
		Range = RANGE,
		Speed = SPEED,
		Tokens = Items.Field[FIELD],

		IsInside = function(pos)
			return Field.Find(pos) == FIELD
		end,
		IsActive = function()
			return Snowbear.Find() == snowbear
		end,
		SetStatus = set_status,
	})

	if State.Humanoid.Health <= 0 then
		Snowbear.Ignore(snowbear)
	elseif result == "Gone" and not Context.Cancelled then
		const console = assert(State.Console)
		console.Log(`{NAME} is gone, collecting Snowflakes and Tickets`)

		Items.TaskPrioTokens.Snowflake = true
		CollectLoot(FIELD, LOOT_TIME, LOOT_WAIT, true, LOOT_DONE_WAIT)
		Items.TaskPrioTokens.Snowflake = nil
	end
	return false
end)

Manager.EnabledTasks.snowbear = true
return nil
