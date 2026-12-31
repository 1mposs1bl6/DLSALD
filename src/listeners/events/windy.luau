const StateConfig = require("@s/core/config").State
const Listeners = require("@s/core/listeners")
const RunService = require("@s/services").RunService

const Windy = require("@s/features/windy")
const Refresh = Windy.Refresh

--- The monster itself is tracked in events/monsters, this is for when she's still hidden or flying to another field
return function()
	const enabled = StateConfig.windy

	if enabled and not Listeners.Get("windy_track") then
		Listeners.Add("windy_track", RunService.Heartbeat:Connect(Windy.Track))
	elseif not enabled then
		Listeners.Disconnect("windy_track")
	end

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
