const StateConfig = require("@s/core/config").State
const Listeners = require("@s/core/listeners")
const Refresh = require("@s/features/windy").Refresh

--- The monster itself is tracked in events/monsters, this is for when she's still hidden
return function()
	const enabled = StateConfig.windy

	if enabled and not Listeners.Get("windy") then
		const bees = workspace:FindFirstChild("NPCBees")
		if bees then
			Listeners.Add("windy", bees.ChildAdded:Connect(Refresh))
		end
	elseif not enabled then
		Listeners.Disconnect("windy")
	end

	Refresh()
end
