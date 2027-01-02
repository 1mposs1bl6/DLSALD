const StateConfig: { [string]: any } = require("@s/core/config").State
const State = require("@s/state")
const Amulets = require("@s/features/amulets")

--- What waits for your answer
const WAITS: { [string]: string? } = {
	Ant = " Atlas waits for that before the next Ant Challenge.",
	Cog = " Auto RBC waits for that before the next run.",
}

--the offer which was already answered or reported
local done: string?

--- Takes the new amulet or keeps the old one if your settings say so.
--- `ours`: we did what it's from, so ask you if we can't decide
--- Returns true if you still have to choose
const function Answer(ours: boolean?): boolean
	const kind, window = Amulets.GetOffer()
	if not kind then
		done = nil
		return false
	end

	const offer = Amulets.Describe(window)
	if done == offer then
		return true
	end

	const auto, keep = StateConfig[kind.ID], StateConfig[kind.ID .. "_old"]
	const console = assert(State.Console)
	local reason = "choose which one to keep"
	local unread = false

	if auto then
		const new = Amulets.GetNew(window)
		if new then
			local equip: boolean
			equip, reason = Amulets.Choose(kind, new, Amulets.GetOld(kind))

			if equip then
				done = offer
				if Amulets.Equip(kind, window, new) then
					console.Log(`Equipped the new {offer}, {reason}`)
				else
					console.Warn(
						`Tried to equip the new {offer}, but the game didn't confirm it. Check your {kind.Title}`
					)
				end
				return false
			end
		else
			unread = true
			reason = "the new one couldn't be read"
		end
	end

	if keep and not unread and Amulets.HasOld(window) then
		if Amulets.KeepOld(window) then
			console.Log(`Kept the old {kind.Title} instead of the {offer}` .. (if auto then `, {reason}` else ""))
			return false
		end
		reason = "the window didn't close"
	end

	done = offer
	if auto or keep or ours then
		const notify = assert(State.Notify)
		notify(
			`New {kind.Title}`,
			`Choose which one to keep, {reason}.{WAITS[kind.Group] or ""}`,
			{ Persistent = true }
		)
	end
	return true
end

--- Someone may change the settings because of the window
const function Retry()
	done = nil
end

return {
	Answer = Answer,
	Retry = Retry,
}
