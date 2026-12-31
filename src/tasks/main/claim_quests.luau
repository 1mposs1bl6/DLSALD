const Manager = require("@s/core/manager")
const State = require("@s/state")
const Config = require("@s/core/config")

const Remotes = require("@s/remotes")
const Quests = require("@s/features/quests")
const QuestNpcs = require("@s/features/quest_npcs")

const CHECK_INTERVAL = 1
local next_check = 0

Manager.Add("claim_quests", function()
	const now = os.clock()
	if now < next_check then
		return true
	end
	next_check = now + CHECK_INTERVAL

	const job = QuestNpcs.FindJob(Remotes.Cache())
	if not job then
		return true
	end

	next_check = 0
	QuestNpcs.Talk(job)
	Quests.Reset()
	return false
end, { "Passive" })

--the switches which also turn this on are handled by the quests task
const function refresh()
	next_check = 0
	Manager.Cancel("claim_quests", QuestNpcs.IsEnabled(), State.Task1, "Cancelled", true)
end

refresh()
Config.OnChange("quest_claim", refresh)

return nil
