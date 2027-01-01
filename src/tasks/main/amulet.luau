const Manager = require("@s/core/manager")
const StateConfig = require("@s/core/config").State
const State = require("@s/state")
const Amulets = require("@s/features/amulets")

const COG = "Cog Amulet"

--the offer which was already answered or reported
local done: string?

Manager.Add("amulet", function()
	const window = Amulets.GetWindow(COG)
	if not window then
		done = nil
		return true
	end

	const offer = Amulets.Describe(window)
	if done == offer then
		return true
	end

	const auto, keep = StateConfig.amulet_cog, StateConfig.amulet_cog_old
	const console = assert(State.Console)
	local reason = "choose which one to keep"
	local unread = false

	if auto then
		const new = Amulets.GetNew(window)
		if new then
			local equip: boolean
			equip, reason = Amulets.Choose(new, Amulets.GetOld())

			if equip then
				done = offer
				if Amulets.Equip(window, new) then
					console.Log(`Equipped the new {offer}, {reason}`)
				else
					console.Warn(`Tried to equip the new {offer}, but the game didn't confirm it. Check your Cog Amulet`)
				end
				return true
			end
		else
			unread = true
			reason = "the new one couldn't be read"
		end
	end

	if keep and not unread and Amulets.HasOld(window) then
		if Amulets.KeepOld(window) then
			console.Log(`Kept the old Cog Amulet instead of the {offer}` .. (if auto then `, {reason}` else ""))
			return true
		end
		reason = "the window didn't close"
	end

	done = offer
	if auto or keep or StateConfig.rbc_enabled then
		const notify = assert(State.Notify)
		notify(
			"New Cog Amulet",
			`Choose which one to keep, {reason}. Auto RBC waits for that before the next run.`,
			{ Persistent = true }
		)
	end
	return true
end)

--someone may change the settings because of the window
const function retry()
	done = nil
end

const Config = require("@s/core/config")
Config.OnChange("amulet_cog", retry)
Config.OnChange("amulet_cog_old", retry)

Manager.EnabledTasks.amulet = true
return nil
