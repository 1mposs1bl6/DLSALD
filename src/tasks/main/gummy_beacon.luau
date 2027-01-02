const Manager = require("@s/core/manager")
const Config = require("@s/core/config")
const StateConfig = Config.State
const State = require("@s/state")

const Field = require("@s/movement/field")
const FieldAvailable = require("@s/features/field_available")
const GummyBeacon = require("@s/features/gummy_beacon")

Manager.Add("gummy_beacon", function()
	const field = GummyBeacon.GetField()
	if not field or not FieldAvailable(field) then
		return true
	end

	if field ~= State.FieldName then
		Field.Set(field, true, true)
	end

	const console = assert(State.Console)
	console.Status(true, `Farming {field} (Gummy Beacon)`)
	return "farm"
end)

const function refresh()
	GummyBeacon.Refresh()
	Manager.Cancel("gummy_beacon", StateConfig.gummy_beacon, State.Task1, "Cancelled", true)
end

refresh()
Config.OnChange("gummy_beacon", refresh)
return nil
