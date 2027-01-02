const Manager = require("@s/core/manager")
const StateConfig = require("@s/core/config").State
const State = require("@s/state")

const Field = require("@s/movement/field")
const FieldBoost = require("@s/features/field_boost")

--- Farms in the field with the strongest boost. The boosters task turns this on
Manager.Add("field_boost", function()
	const best = FieldBoost.GetBest(StateConfig.boosters_min)
	if not best then
		return true
	end

	if best.Field ~= State.FieldName then
		Field.Set(best.Field, true, true)
	end

	const console = assert(State.Console)
	console.Status(true, `Farming {best.Field} (boost x{best.Level}, {math.ceil(best.TimeLeft / 60)} min left)`)
	return "farm"
end)
return nil
