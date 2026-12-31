--- Sends the stats of this account to gumtune.net, so that its page there has something to show.
--- It only sends: nothing on the site can change a setting or control the player through this.

const State = require("@s/state")
const Tasks = require("@s/core/tasks")
const StateConfig = require("@s/core/config").State
const Session = require("@s/listeners/state/session")
const FindField = require("@s/movement/field").Find
const GetUrl = require("@s/integrations").GetUrl

const Remotes = require("@s/remotes")
const Cache = Remotes.Cache
const SecureCall = Remotes.SecureCall

const Services = require("@s/services")
const Player = Services.LocalPlayer
const HttpService = Services.HttpService
const ReplicatedStorage = Services.ReplicatedStorage

const SEND_SECONDS = 60
-- The hive rarely changes, so it is only sent every few times
const HIVE_EVERY = 10
const MAX_RETRY_SECONDS = 600
const MAX_LOGS = 100
const MAX_LOG_LENGTH = 300

const NECTAR_FIELDS: { [string]: { string } } = {
	Comforting = { "Pine Tree Forest", "Bamboo Field", "Dandelion Field" },
	Motivating = { "Rose Field", "Spider Field", "Stump Field", "Mushroom Field" },
	Satisfying = { "Pumpkin Patch", "Pineapple Patch", "Sunflower Field" },
	Refreshing = { "Coconut Field", "Strawberry Field", "Blue Flower Field" },
	Invigorating = { "Pepper Patch", "Mountain Top Field", "Cactus Field", "Clover Field" },
}

type Body = { [string]: any }
type Log = { log_level: string, content: string }

const request_fn = request or http_request
const account_id = tostring(Player.UserId)

-- The console before it was hooked, so that messages about the dashboard are not sent to it
local console: any
local logs: { Log } = {}
local last_log = ""

local current_key = ""
local account_added = false
local blocked = false
local connected = false
local next_send = 0
local retry_seconds = SEND_SECONDS
local times_sent = 0

-- Parts that the site doesn't take or that can't be read, so that the others still get there
const skipped: { [string]: boolean? } = {}

const function add_log(level: string, ...: unknown)
	-- stylua: ignore
	if not StateConfig.dashboard then return end

	const parts = {}
	for i = 1, select("#", ...) do
		parts[i] = tostring((select(i, ...)))
	end

	-- Links can be private, like a webhook or a private server
	local text = table.concat(parts, " ")
	text = string.gsub(text, "<[^>]->", "")
	text = string.gsub(text, "%a+://%S+", "(link)")
	text = string.sub(text, 1, MAX_LOG_LENGTH)

	if text == "" or text == last_log then
		return
	end
	last_log = text

	if #logs >= MAX_LOGS then
		table.remove(logs, 1)
	end
	table.insert(logs, { log_level = level, content = text })
end

const function hook_console()
	console = assert(State.Console)

	const hooked = table.clone(console)
	hooked.Log = function(...)
		add_log("info", ...)
		console.Log(...)
	end
	hooked.Warn = function(...)
		add_log("warning", ...)
		console.Warn(...)
	end
	hooked.Error = function(...)
		add_log("error", ...)
		console.Error(...)
	end
	hooked.Status = function(ignore: boolean?, ...)
		if not ignore then
			add_log("info", ...)
		end
		console.Status(ignore, ...)
	end
	State.Console = hooked
end

const function get_nectar(name: string): number
	const tile = Remotes.GetBuffTile(`{name} Nectar`)
	-- stylua: ignore
	if not tile then return 0 end
	return math.max(0, math.floor(tile.TimerDur - (workspace:GetServerTimeNow() - tile.TimerStart)))
end

const function get_field_nectar(field: string?): string?
	for nectar, fields in NECTAR_FIELDS do
		if field and table.find(fields, field) then
			return nectar
		end
	end
	return nil
end

const function get_planters(): { Body }
	const types = debug.getupvalue((require(ReplicatedStorage.PlanterTypes) :: any).GetTypes, 1)
	const list = {}

	for _, planter in debug.getupvalue(Remotes.LocalPlanters, 1) do
		const data = types[planter.Type]
		if not data or not planter.Active or planter.Collected then
			continue
		end

		const field = FindField(planter.Pos)
		const growth = math.clamp(planter.GrowthPercent, 0, 1)

		table.insert(list, {
			name = data.DisplayName or `{planter.Type} Planter`,
			field = field or "Unknown",
			-- Without the bonus some fields give, so it can be ready earlier
			time_left_seconds = math.floor((1 - growth) * data.MaxGrowth),
			percent_complete = math.floor(growth * 100),
			goal = "",
			nectar = get_field_nectar(field) or "",
			nectar_gain_seconds = 0,
		})
	end
	return list
end

const function get_text(value: any, data: any): string?
	if type(value) == "function" then
		value = SecureCall(value, (ReplicatedStorage :: any).Gui.QuestMenu.QuestMenuData, data)
	end
	return if type(value) == "string" then value else nil
end

const function get_quest(active: any, data: any): Body?
	const quest = Remotes.QuestData[active.Name] :: any
	-- stylua: ignore
	if not quest or not quest.NPC or quest.Hidden then return nil end

	local tasks = quest.Tasks
	-- A copy and no name, because the game would otherwise update the quest while reading it
	const start_values = if active.StartValues then table.clone(active.StartValues) else nil
	const progress = Remotes.QuestProgress(tasks, data, start_values)
	if type(tasks) == "function" then
		tasks = SecureCall(tasks, (ReplicatedStorage :: any).Quests, data)
	end

	const nodes = {}
	for i, info in tasks do
		const current = progress[i]
		if current then
			table.insert(nodes, {
				index = i,
				description = get_text(info.Description, data) or info.Type,
				completed = current[1] >= 1,
				progress = math.floor(current[2] or 0),
				goal = math.floor(current[3] or 1),
			})
		end
	end

	return {
		name = get_text(quest.DisplayName, data) or quest.Name,
		giver = quest.NPC,
		is_main_questline = not quest.Repeatable,
		is_beesmas = quest.Theme == "Xmas",
		nodes = nodes,
	}
end

const function get_quests(): { Body }
	const data = Cache()
	const list = {}

	for _, active in data.Quests.Active do
		-- One quest the game can't describe should not hide the others
		const ok, quest = pcall(get_quest, active, data)
		if ok and quest then
			table.insert(list, quest)
		end
	end
	return list
end

const function get_stats(): Body
	const honey = Player.CoreStats.Honey.Value
	const uptime = os.clock() - Session.Start

	const ok_planters, planters = pcall(get_planters)
	const ok_quests, quests = pcall(get_quests)

	const stats: Body = {
		roblox_account_id = account_id,
		honey = math.floor(honey),
		honey_per_hour = math.floor((honey - Session.HoneyStart) / math.max(uptime, 1) * 3600),
		macro_uptime_seconds = math.floor(uptime),
		planter_states = if ok_planters then planters else {},
		quests = if ok_quests then { quests_list = quests } else nil,
	}
	for nectar in NECTAR_FIELDS do
		stats[`nectar_{string.lower(nectar)}_seconds`] = get_nectar(nectar)
	end
	return stats
end

const function get_inventory(): Body
	const types = debug.getupvalue((require(ReplicatedStorage.EggTypes) :: any).Get, 1)
	const inventory: { [string]: number } = {}

	for id, amount in Cache().Eggs do
		if type(amount) == "number" and amount > 0 then
			const data = types[id]
			const name = if data and type(data.DisplayName) == "string" then data.DisplayName else id
			inventory[name] = (inventory[name] or 0) + math.floor(amount)
		end
	end
	return { roblox_account_id = account_id, inventory = inventory }
end

const function get_hive(): Body
	const slots = {}

	for x, column in Cache().Honeycomb or {} do
		for y, file in column or {} do
			const bee = file :: any
			if bee.Type then
				table.insert(slots, {
					x = tonumber(string.match(x, "%d+")),
					y = tonumber(string.match(y, "%d+")),
					level = bee.Lvl,
					bee_type = `{bee.Type} Bee`,
					is_gifted = bee.Traits ~= nil and table.find(bee.Traits, "Gifted") ~= nil,
				})
			end
		end
	end
	return { roblox_account_id = account_id, slots = slots }
end

const function post(path: string, body: Body): (number?, string)
	const ok, result = pcall(function()
		return request_fn({
			Method = "POST",
			Url = GetUrl(path, "dashboard_api"),
			Headers = {
				["Content-Type"] = "application/json",
				["X-API-Key"] = current_key,
			},
			Body = HttpService:JSONEncode(body),
		})
	end)

	if not ok or type(result) ~= "table" then
		return nil, tostring(result)
	end
	return result.StatusCode, tostring(result.Body or "")
end

const function stop(problem: string)
	const notify = assert(State.Notify)
	notify("Dashboard", problem, { Type = "error" })
	console.Error("Dashboard:", problem)
	blocked = true
end

--- Returns false if the rest should wait, because the site can't be used right now.
const function send(name: string, path: string, body: Body): boolean
	const status, response = post(path, body)

	if status and status >= 200 and status < 300 then
		return true
	elseif status == 401 then
		stop("The API key is wrong. Copy it again from gumtune.net")
		return false
	elseif status == 403 and not string.find(response, "<html", 1, true) then
		stop("gumtune.net refused this account. Your dashboard may be full")
		return false
	elseif status == 404 then
		-- The account was deleted on the site
		account_added = false
	elseif status == 400 or status == 405 or status == 422 then
		console.Error(`Dashboard: gumtune.net did not accept the {name} ({status}). Details are in the F9 console`)
		warn(`[Atlas dashboard] {name} {status}: {string.sub(response, 1, 600)}`)
		skipped[name] = true
		return true
	end

	console.Warn(`Dashboard: could not send the {name} ({status or "no connection"}), trying again later`)
	return false
end

const function send_part(name: string, path: string, build: () -> Body): boolean
	-- stylua: ignore
	if skipped[name] then return true end

	const ok, body = pcall(build)
	if not ok then
		console.Error(`Dashboard: could not read the {name}:`, body)
		skipped[name] = true
		return true
	end
	return send(name, path, body)
end

const function send_logs(): boolean
	-- stylua: ignore
	if skipped.logs or #logs == 0 then return true end

	const batch = logs
	logs = {}

	if send("logs", "logs/batch_new", { roblox_account_id = account_id, logs = batch }) then
		return true
	end

	-- Keep them for the next try, but never more than the limit
	table.move(logs, 1, #logs, #batch + 1, batch)
	while #batch > MAX_LOGS do
		table.remove(batch, 1)
	end
	logs = batch
	return false
end

const function send_all(): boolean
	if not account_added then
		if
			not send("account", "accounts", {
				roblox_account_id = account_id,
				roblox_account_name = Player.Name,
			})
		then
			return false
		end
		account_added = true
	end

	return send_part("stats", "macro-stats", get_stats)
		and send_part("inventory", "inventory", get_inventory)
		and (times_sent % HIVE_EVERY ~= 0 or send_part("hive", "hive-state", get_hive))
		and send_logs()
end

const function reset(key: string)
	current_key = key
	account_added = false
	blocked = false
	connected = false
	next_send = 0
	retry_seconds = SEND_SECONDS
	times_sent = 0
	table.clear(skipped)
end

const function Update()
	const key = if StateConfig.dashboard and type(StateConfig.dashboard_key) == "string"
		then string.match(StateConfig.dashboard_key, "^%s*(.-)%s*$") or ""
		else ""

	if key ~= current_key then
		reset(key)
	end
	if key == "" or blocked or not State.Active or os.clock() < next_send then
		return
	end

	if send_all() then
		retry_seconds = SEND_SECONDS
		times_sent += 1
		if not connected and not skipped.stats then
			connected = true
			console.Log("Dashboard: sending stats to gumtune.net")
		end
	else
		retry_seconds = math.min(retry_seconds * 2, MAX_RETRY_SECONDS)
	end
	next_send = os.clock() + retry_seconds
end

const function Start()
	hook_console()
	Tasks.Add("dashboard", function()
		while true do
			task.wait(1)
			Update()
		end
	end)
end

return {
	Start = Start,
	Update = Update,
}
