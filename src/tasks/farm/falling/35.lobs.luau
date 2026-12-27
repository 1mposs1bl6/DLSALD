const Manager = require("@s/core/manager")
const State = require("@s/state")
const StateConfig = require("@s/core/config").State

const Bucket = require("@s/listeners/state").Items.Lob
const Route = require("@s/tasks/farm/falling/route")

--a lob is caught within 9 studs at any time while it falls
const CATCH_RANGE = 25

--loaded last so its priority doesn't move the other tasks, but it's as important as showers
const priority = assert(Manager.Priorities.showers) + 1

Manager.Add("lobs", function(context, background: boolean?)
	if not next(Bucket) or not StateConfig.quest_lobs then
		Manager.EnabledTasks.lobs = nil
		return true
	end

	-- stylua: ignore start
	const field = State.FieldName
	if not field then return false end
	-- stylua: ignore end

	return Route(context, Bucket, field, math.huge, CATCH_RANGE, true, background)
end, true, { "Loot", "NoWait" }, priority)
return nil
