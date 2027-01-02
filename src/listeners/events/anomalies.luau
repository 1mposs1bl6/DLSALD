const State = require("@s/state")
const Listeners = require("@s/core/listeners")
const Events = require("@s/remotes").Events
const Anomalies = require("@s/features/anomalies")
const Brambles = require("@s/features/anomalies/brambles")

--the parts are added after the folder
const START_DELAY = 1

const function started()
	task.delay(START_DELAY, Anomalies.Refresh)
end

return function()
	const enabled = Anomalies.IsEnabled()

	if enabled and not Listeners.Get("anomalies") then
		const happenings = workspace:FindFirstChild("Happenings")
		if happenings then
			Listeners.Add("anomalies", happenings.ChildAdded:Connect(started))
		end

		const event = Events:FindFirstChild("BrambleAnomalyEvent")
		if event and event:IsA("RemoteEvent") then
			Listeners.Add("anomalies_brambles", event.OnClientEvent:Connect(Brambles.OnEvent))
		end
	elseif not enabled then
		Listeners.Disconnect("anomalies")
		Listeners.Disconnect("anomalies_brambles")

		const t1 = State.Task1
		if t1 and t1.Name == "anomalies" then
			State.Context.Cancelled = true
		end
	end

	Anomalies.Refresh()
end
