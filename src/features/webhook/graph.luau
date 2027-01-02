const Types = require("@s/types")
const State = require("@s/state")
const StateConfig = require("@s/core/config").State

const Player = require("@s/services").LocalPlayer
const Webhook = require("@s/integrations/webhook")

const Format = require("@s/utils/format")
const FormatNum = Format.FormatNum
const FormatTime = Format.FormatTime

const HOUR = 3600
const COLUMNS = 12
const COLUMN_TIME = HOUR / COLUMNS
const ROWS = 6

--an eighth of a row each
const BLOCKS = { "▁", "▂", "▃", "▄", "▅", "▆", "▇", "█" }

const BOSSES: { [string]: boolean? } = {
	crab = true,
	tunnel_bear = true,
	king_beetle = true,
	snowbear = true,
	mondo = true,
	stickbug = true,
	vicious = true,
	windy = true,
	mobs = true,
	stump_snail = true,
	ant_challenge = true,
	anomalies = true,
}

type Graph = {
	Start: number,
	Honey: { number },
	--- Seconds for each activity
	Times: { [string]: number },
}

local graph: Graph = { Start = os.clock(), Honey = {}, Times = {} }

const function get_activity(): string
	const main, farm = State.Task1, State.Task2

	if not StateConfig.autofarm then
		return "Stopped"
	elseif farm and farm.Name == "convert" then
		return "Converting"
	elseif main and BOSSES[main.Name] then
		return "Fighting"
	elseif farm then
		return "Farming"
	end
	return "Walking and other"
end

const function get_url(): string
	const url = StateConfig.webhook_graph_url
	return if type(url) == "string" and url ~= "" then url else StateConfig.webhook_url
end

--- One column of blocks for every 5 minutes
const function draw(honey: { number }): string
	local highest = 0
	for i = 1, COLUMNS do
		highest = math.max(highest, honey[i] or 0)
	end

	const lines: { string } = {}
	for row = ROWS, 1, -1 do
		const cells: { string } = {}

		for i = 1, COLUMNS do
			const height = if highest > 0 then (honey[i] or 0) / highest * ROWS * 8 else 0
			--even a little honey is visible
			const filled = math.round(height) - (row - 1) * 8
			const block = if filled >= 8
				then BLOCKS[8]
				elseif filled >= 1 then BLOCKS[filled]
				elseif row == 1 and height > 0 then BLOCKS[1]
				else " "
			table.insert(cells, string.rep(block, 2))
		end
		table.insert(lines, table.concat(cells, " "))
	end

	table.insert(lines, `0m{string.rep(" ", 13)}30m{string.rep(" ", 14)}60m`)
	return table.concat(lines, "\n")
end

const function Send(test: boolean?): boolean
	const now = os.clock()
	const elapsed = math.max(now - graph.Start, 1)

	local total, highest = 0, 0
	for i = 1, COLUMNS do
		const honey = graph.Honey[i] or 0
		total += honey
		highest = math.max(highest, honey)
	end

	const names: { string } = {}
	for name in graph.Times do
		table.insert(names, name)
	end
	table.sort(names, function(a, b)
		return graph.Times[a] > graph.Times[b]
	end)

	const times: { string } = {}
	for _, name in names do
		table.insert(times, `{name}: {math.round(graph.Times[name] / elapsed * 100)}%`)
	end

	const embed = Webhook.CreateEmbed(
		if test then "Graph Test" else "Last Hour",
		`\`\`\`\n{draw(graph.Honey)}\n\`\`\``
	)
	const fields: { Types.WebhookField } = {
		{ name = "Honey:", value = FormatNum(total), inline = true },
		{ name = "Honey Per Hour:", value = FormatNum(total / elapsed * HOUR), inline = true },
		{ name = "Best 5 Minutes:", value = FormatNum(highest), inline = true },
	}

	if #times > 0 then
		table.insert(fields, { name = "Time:", value = table.concat(times, "\n"), inline = true })
	end
	if test then
		table.insert(fields, { name = "Measured For:", value = FormatTime(elapsed), inline = true })
	end

	embed.fields = fields
	return Webhook.Post({ embed }, nil, nil, get_url())
end

--- Measures what happens and sends it every hour
const function Run()
	const honey = Player.CoreStats.Honey
	local last = honey.Value
	graph = { Start = os.clock(), Honey = {}, Times = {} }

	while true do
		const waited = task.wait(1)
		const current = honey.Value
		const now = os.clock()
		const column = math.clamp((now - graph.Start) // COLUMN_TIME + 1, 1, COLUMNS)

		--spending honey isn't a part of it
		graph.Honey[column] = (graph.Honey[column] or 0) + math.max(current - last, 0)
		last = current

		const activity = get_activity()
		graph.Times[activity] = (graph.Times[activity] or 0) + waited

		if now - graph.Start >= HOUR then
			Send()
			graph = { Start = os.clock(), Honey = {}, Times = {} }
			last = honey.Value
		end
	end
end

return {
	Draw = draw,
	GetURL = get_url,
	Run = Run,
	Send = Send,
}
