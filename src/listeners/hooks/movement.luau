const State = require("@s/state")
const Context = State.Context
const Hooks = require("@s/listeners/state").List

const func = require("@s/remotes").CameraTools.DisablePlayerMovement
local original: (...unknown) -> ...unknown

const function on_event()
	--dialogs also freeze the player, the task which opened one has to stay to pick the option
	if not State.Talking then
		Context.Cancelled = true
	end
	return original()
end

if func then
	original = hookfunction(func, newcclosure(on_event))
	Hooks[func] = true
end
return nil
