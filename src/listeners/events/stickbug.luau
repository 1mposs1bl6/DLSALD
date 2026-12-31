const StateConfig = require("@s/core/config").State
const Listeners = require("@s/core/listeners")
const Events = require("@s/remotes").Events
const StickBug = require("@s/features/stickbug")

return function()
	const enabled = StateConfig.stickbug

	if enabled and not Listeners.Get("stickbug") then
		const event = Events:FindFirstChild("StickBugEvent")
		if event and event:IsA("RemoteEvent") then
			Listeners.Add("stickbug", event.OnClientEvent:Connect(StickBug.OnEvent))
			task.spawn(StickBug.ReadWindow)
		end
	elseif not enabled then
		Listeners.Disconnect("stickbug")
		StickBug.Challenge.EndTime = 0
	end

	StickBug.Refresh()
end
