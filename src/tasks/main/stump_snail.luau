const Manager = require("@s/core/manager")
const OnChange = require("@s/core/config").OnChange
const StateConfig = require("@s/core/config").State
const State = require("@s/state")

const Remotes = require("@s/remotes")
const RBC = require("@s/features/rbc")
const Items = require("@s/listeners/state").Items

const Field = require("@s/movement/field")
const FieldNames = Field.FieldNames
const GetHealth = require("@s/features/duel").GetHealth

const FIELD = "Stump Field"

--- The farm task avoid_snail keeps us away from it while we farm there
Manager.Add("stump_snail", function()
	if not FieldNames[FIELD] or not Remotes.IsMobReady("StumpSnail") or RBC.GetChallenge(Remotes.Cache()) then
		return true
	end

	if State.FieldName ~= FIELD then
		Field.Set(FIELD, true, true)
	end

	const snail = Items.StumpSnail
	const health = if snail then GetHealth(snail) else nil
	const console = assert(State.Console)
	console.Status(
		true,
		if health
			then `Farming {FIELD}, Stump Snail has {string.format("%.1f", health * 100)}% health left`
			else `Farming {FIELD} to find Stump Snail`
	)
	return "farm"
end)

const function refresh()
	Manager.Cancel("stump_snail", StateConfig.snail, State.Task1, "Cancelled", true)
end

refresh()
OnChange("snail", refresh)
return nil
