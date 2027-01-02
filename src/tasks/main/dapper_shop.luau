const Types = require("@s/types")
const Manager = require("@s/core/manager")
const Tasks = require("@s/core/tasks")
const Config = require("@s/core/config")
const StateConfig = Config.State

const State = require("@s/state")
const Remotes = require("@s/remotes")
const Move = require("@s/movement").Move
const ShopPos = require("@s/movement/shops").DapperBeequipShop
const Beequips = require("@s/features/beequips")

const CHECK_INTERVAL = 30
const RETRY_COOLDOWN = 300
const DELETE_INTERVAL = 60
const MIN_BEES = 10

local next_check = 0
local told_closed = false

Manager.Add("dapper_shop", function(context)
	const now = os.clock()
	if now < next_check then
		return true
	end
	next_check = now + CHECK_INTERVAL

	const data = Remotes.Cache()
	const offers = if State.Bees >= MIN_BEES then Beequips.GetOffers(data, StateConfig.dapper_slots) else {}
	if #offers == 0 then
		return true
	end

	const console = assert(State.Console)
	if not Remotes.IsGateOpen("Dapper Shop", data) then
		next_check = now + RETRY_COOLDOWN
		if not told_closed then
			told_closed = true
			console.Warn("Dapper Bear's Shop only lets you in with a Propeller Hat and Hiking Boots, or better ones")
		end
		return true
	end
	told_closed = false

	console.Status(nil, "Buying", offers[1].Name)
	if not Move(ShopPos, "Dapper Bear's Shop") then
		if not context.Cancelled then
			next_check = os.clock() + RETRY_COOLDOWN
			console.Warn("Failed to reach Dapper Bear's Shop")
		end
		return false
	end

	--they could have changed on the way
	for _, offer in Beequips.GetOffers(Remotes.Cache(), StateConfig.dapper_slots) do
		if context.Cancelled then
			return false
		end

		const text = string.format("%s (%.1f stars)", offer.Name, offer.Potential)
		if Beequips.Buy(offer) then
			console.Log("Bought", text)
		else
			next_check = os.clock() + RETRY_COOLDOWN
			console.Warn(`Couldn't buy {text}, trying again in 5 minutes`)
		end
		task.wait(1)
	end
	return not context.Cancelled
end, { "Passive" })

const function refresh()
	next_check = 0
	Manager.Cancel("dapper_shop", StateConfig.dapper, State.Task1, "Cancelled", true)
end

const function refresh_delete()
	if not StateConfig.bq_del then
		Tasks.Cancel("bq_del")
		return
	end

	Tasks.Add("bq_del", function()
		while true do
			if State.Active then
				Beequips.DeleteUnwanted()
			end
			task.wait(DELETE_INTERVAL)
		end
	end)
end

const function on_toggle(value: Types.ConfigValue?, _old: Types.ConfigValue?, loaded: boolean?)
	if value == true and not loaded then
		const notify = assert(State.Notify)
		notify("Auto Buy Beequips", "Choose what it can buy in Beequips To Buy")
	end
	refresh()
end

refresh()
refresh_delete()
Config.OnChange("dapper", on_toggle)
Config.OnChange("dapper_slots", refresh)
Config.OnChange("bq_del", refresh_delete)
return nil
