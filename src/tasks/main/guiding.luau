const Manager = require("@s/core/manager")
const Config = require("@s/core/config")
const StateConfig = Config.State
const State = require("@s/state")

const Field = require("@s/movement/field")
const GuidingStar = require("@s/features/guiding_star")

Manager.Add("guiding", function()
	const field = GuidingStar.GetField()
	if not field then
		return true
	end

	if field ~= State.FieldName then
		Field.Set(field, true, true)
	end

	const console = assert(State.Console)
	console.Status(true, `Farming {field} (Guiding Star)`)
	return "farm"
end)

const function refresh()
	Manager.Cancel("guiding", StateConfig.guiding, State.Task1, "Cancelled", true)
end

refresh()
Config.OnChange("guiding", refresh)
return nil
