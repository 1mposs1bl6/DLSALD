const Types = require("@s/types")
const State = require("@s/state")
const Context = State.Context
const StateConfig = require("@s/core/config").State

const Remotes = require("@s/remotes")
const Movement = require("@s/movement")
const QuestItems = require("@s/features/quest_items")
const Recipes: { [string]: { Item: string, Ingredients: { [string]: number } }? } =
	require("@s/utils/constants/quest_recipes")

--the same for every recipe
const SECONDS_PER_ITEM = 300
const RETRY = 300

local retry_at = 0
local warned: string?

const function warn_once(message: string)
	if warned ~= message then
		warned = message
		const console = assert(State.Console)
		console.Warn(message)
	end
end

--- The blender also works while you're offline
const function seconds_left(order: Types.BlenderOrder, data: Types.ClientStatCache): number
	const load_time, playtime = data.LoadTime, data.PlaytimeAtLoad
	if not load_time or not playtime then
		return math.huge
	end

	const now = playtime + (data.OfflineProgressTime or 0) + workspace:GetServerTimeNow() - load_time
	return order.Count * SECONDS_PER_ITEM - (now - order.StartTime)
end

const function get_max(ingredients: { [string]: number }, data: Types.ClientStatCache): number
	local max = math.huge
	for item, amount in ingredients do
		max = math.min(max, math.floor((data.Eggs[item :: Types.EggTypeName] or 0) / amount))
	end
	return max
end

const function go_to_blender(): boolean
	const toy = workspace.Toys:FindFirstChild("Blender")
	const platform = if toy then toy:FindFirstChild("Platform") else nil
	return platform ~= nil and platform:IsA("BasePart") and Movement.Move(platform.Position, "Blender")
end

--- Starts the blender or takes out what's finished. Returns nil if there's nothing to do, false if it was cancelled
return function(quest: Types.QuestData): boolean?
	if os.clock() < retry_at then
		return nil
	end

	const data = Remotes.Cache()
	const console = assert(State.Console)
	const order = data.BlenderState

	if order then
		if seconds_left(order, data) > 0 then
			return nil
		end

		console.Status(true, "Taking the items out of the Blender", `({quest.Title})`)
		if not go_to_blender() then
			retry_at = os.clock() + (if Context.Cancelled then 0 else RETRY)
			return false
		end

		--this cancels an order if it isn't finished, so it has to be the same one
		const current = Remotes.Cache().BlenderState
		if current and seconds_left(current, Remotes.Cache()) <= 0 then
			Remotes.Event.BlenderCommand("StopOrder")
			Remotes.Cache().BlenderState = nil
			console.Log(`Took {current.Count} items out of the Blender`)
			retry_at = os.clock() + 5
		end
		return not Context.Cancelled
	end

	const name = StateConfig.quest_craft_item
	const recipe = Recipes[name]
	if not recipe then
		return nil
	end

	const count = math.min(QuestItems.GetMissing(quest), get_max(recipe.Ingredients, data))
	if count <= 0 then
		retry_at = os.clock() + 30
		warn_once(`Not enough ingredients to craft {name} for {quest.Title}`)
		return nil
	end

	console.Status(true, `Crafting {count} {name}`, `({quest.Title})`)
	if not go_to_blender() then
		retry_at = os.clock() + (if Context.Cancelled then 0 else RETRY)
		return false
	end

	const placed = Remotes.Event.BlenderCommand("PlaceOrder", { Recipe = recipe.Item, Count = count })
	if placed then
		Remotes.Cache().BlenderState = placed
		retry_at = os.clock() + 5
		console.Log(`Crafting {count} {name}, this takes {count * SECONDS_PER_ITEM // 60} minutes`)
	else
		retry_at = os.clock() + RETRY
		warn_once(`The Blender didn't accept {name}, you need the field badges for this recipe`)
	end
	return not Context.Cancelled
end
