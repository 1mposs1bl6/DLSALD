--- Finds the Snowbear in Spider Field, ours or anyone else's
const StateConfig = require("@s/core/config").State
const Manager = require("@s/core/manager")
const Items = require("@s/listeners/state").Items
const FieldNames = require("@s/movement/field").FieldNames

const FIELD = "Spider Field"
const IGNORE_TIME = 90

const ignored: { [Instance]: number? } = setmetatable({}, { __mode = "k" }) :: any

const function Find(): Model?
	if not StateConfig.snowbear or not FieldNames[FIELD] then
		return nil
	end

	for instance in Items.Snowbear do
		if
			instance:IsA("Model")
			and instance:IsDescendantOf(workspace)
			and os.clock() >= (ignored[instance] or 0)
		then
			return instance
		end
	end
	return nil
end

const function Ignore(snowbear: Instance)
	ignored[snowbear] = os.clock() + IGNORE_TIME
end

--- Stops less important tasks as soon as it's there, it melts after a minute
const function Refresh()
	if Find() then
		Manager.CancelTask1("snowbear")
	end
end

return {
	FIELD = FIELD,
	Find = Find,
	Ignore = Ignore,
	Refresh = Refresh,
}
