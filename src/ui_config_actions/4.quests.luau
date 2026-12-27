const Types = require("@s/types")

const Config = require("@s/core/config")
const OnChange = Config.OnChange
const StateConfig = Config.State

const EnabledTasks = require("@s/core/manager").EnabledTasks
const BloomsToggle = require("@s/listeners/functions/blooms")

OnChange("quest_near_blooms", function(value: Types.ConfigValue?)
	BloomsToggle(value)
	if not value and not StateConfig.blooms then
		EnabledTasks.blooms = nil
	end
end)

return true
