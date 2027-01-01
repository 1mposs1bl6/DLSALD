const State = require("@s/state")
const Context = State.Context

const Services = require("@s/services")
const Player = Services.LocalPlayer
const WaitWhile = Services.WaitWhile

const Button = require("@s/remotes").Button
const DialogFeature = require("@s/features/dialog")
const Dialog = DialogFeature.Gui

const OPEN_TIMEOUT = 4

export type TalkResult = {
	--- False if the dialog never opened
	Opened: boolean,
	--- False if it got stuck or was cancelled
	Finished: boolean,
	--- If the wanted option was picked
	Picked: boolean,
}

--- Opens the dialog of an npc next to us and goes through it.
--- The game freezes the player for dialogs, which cancels the current task unless it's known that we opened it.
--- Without that, the "menus" task takes over and closes the dialog with "Cancel"
---
--- `option`: text of the option to pick
--- `on_open`: runs next to the dialog, for other windows it opens
const function Talk(npc: Instance, option: string?, on_open: (() -> ())?): TalkResult
	State.Talking = true
	Button("NPCs", nil, Player, npc)

	const opened = WaitWhile(function()
		return not Context.Cancelled and not Dialog.Visible
	end, OPEN_TIMEOUT)

	if not opened or Context.Cancelled then
		State.Talking = nil
		return { Opened = opened, Finished = false, Picked = false }
	end

	if on_open then
		task.spawn(on_open)
	end

	const finished, picked = DialogFeature.Run(option)
	State.Talking = nil
	return { Opened = true, Finished = finished, Picked = picked }
end

return Talk
