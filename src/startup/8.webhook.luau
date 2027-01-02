const State = require("@s/state")
const Tasks = require("@s/core/tasks")

const Config = require("@s/core/config")
const StateConfig = Config.State
const OnChange = Config.OnChange

const Dashboard = require("@s/integrations/dashboard")
const DashboardStats = require("@s/integrations/dashboard_stats")
const SendWebhook = require("@s/features/webhook")
const WatchQuests = require("@s/features/webhook/quests")
const Graph = require("@s/features/webhook/graph")
const ItemPacksToggle = require("@s/listeners/events/item_packs")

const function refresh(initial_delay: number)
	Tasks.Cancel("webhook")

	if StateConfig.webhook then
		Tasks.Add("webhook", function()
			task.wait(initial_delay)

			while true do
				SendWebhook()
				task.wait(StateConfig.webhook_interval * 60)
			end
		end)
	end
end

const function refresh_quests()
	ItemPacksToggle()
	const enabled = StateConfig.webhook and StateConfig.webhook_quest_done

	if not enabled then
		Tasks.Cancel("webhook_quests")
		return
	end

	if not Tasks.Get("webhook_quests") then
		Tasks.Add("webhook_quests", WatchQuests)
	end
end

OnChange("webhook", function()
	refresh(4)
	refresh_quests()
end)

OnChange("webhook_interval", function()
	refresh(StateConfig.webhook_interval * 60)
end)

OnChange("webhook_beequips", ItemPacksToggle)
OnChange("webhook_stickers", ItemPacksToggle)
OnChange("webhook_quest_done", refresh_quests)

OnChange("webhook_test", function()
	if StateConfig.webhook_url == "" then
		const notify = assert(State.Notify)
		notify("Webhook", "Add a webhook URL first", { Type = "error" })
		return
	end

	Tasks.Add("webhook_test", function()
		SendWebhook(true)
	end)
end)

const function refresh_graph()
	if not StateConfig.webhook_graph or Graph.GetURL() == "" then
		Tasks.Cancel("webhook_graph")
	elseif not Tasks.Get("webhook_graph") then
		Tasks.Add("webhook_graph", Graph.Run)
	end
end

OnChange("webhook_graph", refresh_graph)
Config.Subscribe("webhook_graph_url", refresh_graph)
Config.Subscribe("webhook_url", refresh_graph)

OnChange("webhook_graph_test", function()
	if Graph.GetURL() == "" then
		const notify = assert(State.Notify)
		notify("Webhook", "Add a webhook URL first", { Type = "error" })
		return
	end

	Tasks.Add("webhook_graph_test", function()
		Graph.Send(true)
	end)
end)

OnChange("dashboard", Dashboard.Connect)
OnChange("dashboard_key", Dashboard.Connect)
OnChange("dashboard_control", Dashboard.Connect)
DashboardStats.Start()

refresh(4)
refresh_quests()
refresh_graph()
return nil
