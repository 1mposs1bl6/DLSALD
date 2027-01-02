const Listeners = require("@s/core/listeners")
const Services = require("@s/services")
const Players = Services.Players
const Player = Services.LocalPlayer

const LISTENERS = { "anonymous_alerts", "anonymous_hives", "anonymous_players" }
const REPLACEMENT = "Player"

--- What the labels said before
const originals: { [TextLabel]: string? } = setmetatable({}, { __mode = "k" }) :: any
const connections: { [TextLabel]: RBXScriptConnection? } = setmetatable({}, { __mode = "k" }) :: any

const function escape(name: string): string
	return (string.gsub(name, "%p", "%%%0"))
end

--- Replaces the names of everyone in the server
const function Hide(text: string): string
	const names: { string } = {}

	for _, player in Players:GetPlayers() do
		for _, name in { player.Name, player.DisplayName } do
			if name ~= "" and not table.find(names, name) then
				table.insert(names, name)
			end
		end
	end

	--a name can be a part of a longer one
	table.sort(names, function(a: string, b: string)
		return #a > #b
	end)

	for _, name in names do
		if name ~= REPLACEMENT then
			text = string.gsub(text, escape(name), REPLACEMENT)
		end
	end
	return text
end

const function update(label: TextLabel)
	const text = label.Text
	const hidden = Hide(text)

	if hidden ~= text then
		originals[label] = text
		label.Text = hidden
	end
end

const function add(label: Instance)
	if not label:IsA("TextLabel") or connections[label] then
		return
	end

	connections[label] = label:GetPropertyChangedSignal("Text"):Connect(function()
		update(label)
	end)
	update(label)
end

const function add_hive(instance: Instance)
	if instance.Name == "OwnerName" then
		add(instance)
	end
end

return function(enabled: unknown)
	if enabled == true and not Listeners.Get("anonymous_alerts") then
		const hives = workspace:FindFirstChild("Honeycombs")
		const alerts = Player.PlayerGui.ScreenGui.Alerts

		Listeners.Add("anonymous_alerts", alerts.ChildAdded:Connect(add))
		for _, label in alerts:GetChildren() do
			add(label)
		end

		if hives then
			Listeners.Add("anonymous_hives", hives.DescendantAdded:Connect(add_hive))
			for _, instance in hives:GetDescendants() do
				add_hive(instance)
			end
		end

		--a hive can get its name before we know the player
		Listeners.Add(
			"anonymous_players",
			Players.PlayerAdded:Connect(function()
				for label in connections do
					update(label)
				end
			end)
		)
	elseif enabled ~= true then
		for _, name in LISTENERS do
			Listeners.Disconnect(name)
		end

		for label, connection in connections do
			if connection then
				connection:Disconnect()
			end

			const original = originals[label]
			if original and label.Text == Hide(original) then
				label.Text = original
			end
		end

		table.clear(connections)
		table.clear(originals)
	end
end
