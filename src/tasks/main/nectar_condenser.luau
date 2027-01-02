const Types = require("@s/types")
const Manager = require("@s/core/manager")
const Config = require("@s/core/config")
const StateConfig = Config.State

const State = require("@s/state")
const Context = State.Context

const Remotes = require("@s/remotes")
const Move = require("@s/movement").Move
const WaitWhile = require("@s/services").WaitWhile

const GetNectarHours = require("@s/features/planters").GetNectarHours
const Nectars = require("@s/utils/constants/planters/nectars")

--a vial costs 12 hours of its nectar, and the game stops at 10 vials
const COST_HOURS = 12
const MAX_VIALS = 10
const MIN_BEES = 35

const CHECK_INTERVAL = 30
const RETRY_COOLDOWN = 300

local next_check = 0

--- The allowed nectar with the most time left
const function get_nectar(data: Types.ClientStatCache): string?
	local best: string?
	local best_hours = COST_HOURS

	for _, nectar in Nectars do
		const vials = data.Eggs[`{nectar}Vial` :: Types.EggTypeName] or 0
		if not StateConfig.condenser_nectars[nectar] or vials >= MAX_VIALS then
			continue
		end

		const hours = GetNectarHours(nectar)
		if hours >= best_hours then
			best = nectar
			best_hours = hours
		end
	end
	return best
end

Manager.Add("nectar_condenser", function(context)
	const now = os.clock()
	if now < next_check then
		return true
	end
	next_check = now + CHECK_INTERVAL

	const nectar = if State.Bees >= MIN_BEES then get_nectar(Remotes.Cache()) else nil
	const toy = workspace.Toys:FindFirstChild("Nectar Condenser")
	const platform = if toy then toy:FindFirstChild("Platform") else nil

	if not nectar or not platform or not platform:IsA("BasePart") then
		return true
	end

	const console = assert(State.Console)
	console.Status(nil, `Making a {nectar} Vial`)

	if not Move(platform.Position, "Nectar Condenser") then
		if not context.Cancelled then
			next_check = os.clock() + RETRY_COOLDOWN
			console.Warn("Failed to reach the Nectar Condenser")
		end
		return false
	end

	const before = GetNectarHours(nectar)
	if before < COST_HOURS then
		return true
	end

	(Remotes.Event :: any).NectarCondenser(nectar)

	const made = WaitWhile(function()
		return not Context.Cancelled and GetNectarHours(nectar) > before - COST_HOURS / 2
	end, 10)

	if made and not context.Cancelled then
		console.Log(`Made a {nectar} Vial out of 12 hours of nectar`)
		next_check = 0
	elseif not made then
		next_check = os.clock() + RETRY_COOLDOWN
		console.Warn("The Nectar Condenser didn't react, trying again in 5 minutes")
	end
	return not context.Cancelled
end, { "Passive" })

const function refresh(value: Types.ConfigValue?, _old: Types.ConfigValue?, loaded: boolean?)
	if value == true and not loaded and not next(StateConfig.condenser_nectars) then
		const notify = assert(State.Notify)
		notify("Auto Nectar Condenser", "Select at least one nectar below")
	end

	next_check = 0
	Manager.Cancel("nectar_condenser", StateConfig.condenser, State.Task1, "Cancelled", true)
end

refresh()
Config.OnChange("condenser", refresh)
Config.OnChange("condenser_nectars", function()
	next_check = 0
end)
return nil
