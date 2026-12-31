const Manager = require("@s/core/manager")
const State = require("@s/state")
const NeedsStacks = require("@s/features/precise").NeedsStacks

Manager.Add("precise_maintain", function(context)
	if not context.Precise or not NeedsStacks() then
		return true
	end

	for _, entry in Manager.Fallback do
		if entry.Name == "precise" then
			State.Task2 = entry
			return entry.FN(context)
		end
	end

	return true
end, { "NoFarm" })
return nil
