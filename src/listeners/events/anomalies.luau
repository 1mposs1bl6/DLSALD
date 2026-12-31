const State = require("@s/state")
const Listeners = require("@s/core/listeners")
const Anomalies = require("@s/features/anomalies")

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
	elseif not enabled then
		Listeners.Disconnect("anomalies")

		const t1 = State.Task1
		if t1 and t1.Name == "anomalies" then
			State.Context.Cancelled = true
		end
	end

	Anomalies.Refresh()
end
