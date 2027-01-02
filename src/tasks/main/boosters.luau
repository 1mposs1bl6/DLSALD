const Manager = require("@s/core/manager")
const Config = require("@s/core/config")
const StateConfig = Config.State
const State = require("@s/state")

const Boosters = require("@s/features/boosters")

Manager.Add("boosters", function()
	--the rbc task uses them itself
	if StateConfig.rbc_enabled and StateConfig.rbc_boosters and StateConfig.rbc_booster_srbc then
		return true
	end

	const result = Boosters.UseToys()
	if result ~= nil then
		return false
	end

	Boosters.UseItems(StateConfig.boosters_wanted)
	return true
end)

const function refresh()
	Boosters.Reset()
	Manager.Cancel("boosters", StateConfig.boosters_enabled, State.Task1, "Cancelled", true)
	Manager.Cancel("field_boost", StateConfig.boosters_enabled, State.Task1, "Cancelled", true)
end

refresh()
Config.OnChange("boosters_enabled", refresh)
Config.OnChange("boosters_allowed", Boosters.Reset)
return nil
