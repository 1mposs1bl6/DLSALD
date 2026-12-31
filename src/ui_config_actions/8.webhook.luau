const State = require("@s/state")
const OnChange = require("@s/core/config").OnChange
const GetUrl = require("@s/integrations").GetUrl
const Player = require("@s/services").LocalPlayer

OnChange("dashboard_copy", function()
	const notify = assert(State.Notify)
	setclipboard(GetUrl(`account/{Player.UserId}`, "dashboard"))
	notify("Dashboard", "Copied the link!")
end)

return true
