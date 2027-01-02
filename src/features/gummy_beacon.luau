--- Gummy Bear shoots at 5 fields for one minute each after the Gummy Beacon was used
const StateConfig = require("@s/core/config").State
const Manager = require("@s/core/manager")
const Listeners = require("@s/core/listeners")

const FieldNames = require("@s/movement/field").FieldNames
const Player = require("@s/services").LocalPlayer
const TextChatService = game:GetService("TextChatService")

const MESSAGE = "Sight set on"
const SIEGE_TIME = 60
const MIN_TIME_LEFT = 5

local target: string?
local ends_at = 0

const function on_text(text: string)
	const _, message_end = string.find(text, MESSAGE, 1, true)
	if not message_end then
		return
	end

	for field in FieldNames do
		if string.find(text, field, message_end, true) then
			--the same message can come twice
			if target ~= field or os.clock() > ends_at then
				target = field
				ends_at = os.clock() + SIEGE_TIME
				Manager.CancelTask1("gummy_beacon")
			end
			return
		end
	end
	target = nil
end

const function GetField(): string?
	if not target or os.clock() > ends_at - MIN_TIME_LEFT or StateConfig.gummy_beacon_fields_bl[target] then
		return nil
	end
	return target
end

--- It's announced in the chat and at the side of the screen
const function Refresh()
	if not StateConfig.gummy_beacon then
		Listeners.Disconnect("beacon_chat")
		Listeners.Disconnect("beacon_alerts")
		target = nil
		return
	end

	if Listeners.Get("beacon_chat") then
		return
	end

	Listeners.Add(
		"beacon_chat",
		TextChatService.MessageReceived:Connect(function(message)
			on_text(message.Text)
		end)
	)

	const gui = Player.PlayerGui:FindFirstChild("ScreenGui")
	const alerts = if gui then gui:FindFirstChild("Alerts") else nil
	if alerts then
		Listeners.Add(
			"beacon_alerts",
			alerts.ChildAdded:Connect(function(instance)
				task.defer(function()
					if instance:IsA("TextLabel") then
						on_text(instance.Text)
					end
				end)
			end)
		)
	end
end

return {
	OnText = on_text,
	GetField = GetField,
	Refresh = Refresh,
}
