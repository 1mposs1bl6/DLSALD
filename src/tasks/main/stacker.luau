const Types = require("@s/types")
const Manager = require("@s/core/manager")
const Tasks = require("@s/core/tasks")

const State = require("@s/state")
const Context = State.Context

const Config = require("@s/core/config")
const StateConfig = Config.State

const Remotes = require("@s/remotes")
const Move = require("@s/movement").Move

const Services = require("@s/services")
const Player = Services.LocalPlayer
const WaitWhile = Services.WaitWhile
const DiscardUnwanted = require("@s/features/sticker_discard").DiscardUnwanted

const CHECK_INTERVAL = 5
const RETRY_COOLDOWN = 60
const DISCARD_INTERVAL = 60

local next_check = 0
local next_use = 0

const function is_allowed(sticker: Types.Sticker): boolean
	return sticker.CosmeticType == "Sticker"
		and not string.find(sticker.Name, "Star Sign", 1, true)
		and StateConfig.stacker_stickers[sticker.Name] == true
end

const function get_offering(data: Types.ClientStatCache): ((Types.StickerFile | "Tickets")?, string?)
	if next(StateConfig.stacker_stickers) then
		for _, file in Remotes.GetStackStickers(data) do
			const sticker = Remotes.GetStickerType(file)

			if sticker and is_allowed(sticker) and not file:IsPlaced() then
				return file, sticker.Name
			end
		end
	end

	if StateConfig.stacker_tickets and (data.Eggs.Ticket or 0) >= Remotes.STACK_TICKET_COST then
		return "Tickets", `{Remotes.STACK_TICKET_COST} tickets`
	end

	return nil, nil
end

const function is_usable(toy: Instance): boolean
	const _text, _color, disabled = Remotes.Button("Toys", true, Player, toy)
	return not disabled
end

Manager.Add("stacker", function(context, rbc)
	const now = os.clock()
	if now < next_check or now < next_use then
		return true
	elseif not rbc and StateConfig.rbc_enabled and StateConfig.rbc_stacker and StateConfig.rbc_stacker_rbc then
		--saves it for the challenge
		return true
	end

	const data = Remotes.Cache()
	const cooldown = Remotes.GetStackCooldown(data)
	next_check = now + math.max(cooldown, CHECK_INTERVAL)

	if cooldown > 0 then
		return true
	end

	const toy = workspace.Toys:FindFirstChild("Sticker Stack")
	const platform = if toy then toy:FindFirstChild("Platform") else nil

	if not toy or not platform or not platform:IsA("BasePart") or not is_usable(toy) then
		return true
	end

	const planned, planned_name = get_offering(data)
	if not planned then
		return true
	end

	const console = assert(State.Console)
	console.Status(nil, "Doing Sticker Stacker", `({planned_name})`)

	if not Move(platform.Position, "Sticker Stacker") then
		if not context.Cancelled then
			next_check = os.clock() + RETRY_COOLDOWN
			console.Warn("Failed to reach the Sticker Stacker")
		end

		return false
	end

	const offering = get_offering(Remotes.Cache())
	if not offering or not is_usable(toy) then
		return true
	end

	next_use = os.clock() + RETRY_COOLDOWN
	Remotes.ListenToStack()
	Remotes.Event.StickerStackActivate(offering)

	const activated = WaitWhile(function()
		return not Context.Cancelled and Remotes.GetStackCooldown(Remotes.Cache()) <= 0
	end, 10)

	if not activated then
		console.Warn("Sticker Stack boost did not start, retrying in", RETRY_COOLDOWN, "seconds")
	end

	return not context.Cancelled
end, { "Passive" })

const function refresh()
	next_check = 0
	Manager.Cancel("stacker", StateConfig.stacker, State.Task1, "Cancelled", true)
end

const function refresh_discard()
	if not StateConfig.stacker_discard then
		Tasks.Cancel("stacker_discard")
		return
	end

	Tasks.Add("stacker_discard", function()
		while true do
			if State.Active then
				DiscardUnwanted()
			end
			task.wait(DISCARD_INTERVAL)
		end
	end)
end

refresh()
refresh_discard()
Config.OnChange("stacker_discard", refresh_discard)
Config.OnChange("stacker", refresh)
Config.OnChange("stacker_tickets", refresh)
Config.OnChange("stacker_stickers", refresh)
return nil
