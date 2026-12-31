const State = require("@s/state")
const Context = State.Context

const Services = require("@s/services")
const RunService = Services.RunService
const Player = Services.LocalPlayer

const Dialog = Player.PlayerGui.ScreenGui.NPC
const Options = Dialog.OptionFrame

const SecureCall = require("@s/remotes/secure_call")
const Mask = Player.PlayerGui.Camera.Controllers.NPC

const DIALOG_STALL_TIMEOUT = 10

--- `prefer`: picks the option containing this text when it's available
--- The second result is true if that option was picked
const function DoDialog(prefer: string?): (boolean, boolean)
	local picked = false
	local last_text = Dialog.TextBox.Text
	local last_options = Options.Visible
	local last_change = os.clock()

	while Dialog.Visible and RunService.Heartbeat:Wait() do
		if Context.Cancelled then
			return false, picked
		end

		const text = Dialog.TextBox.Text
		const options_visible = Options.Visible

		if text ~= last_text or options_visible ~= last_options then
			last_text = text
			last_options = options_visible
			last_change = os.clock()
		elseif os.clock() - last_change >= DIALOG_STALL_TIMEOUT then
			const console = assert(State.Console)
			console.Warn("NPC dialog stalled")
			return false, picked
		end

		if Options.Visible then
			local option = Options.Option1
			local found_cancel = false
			local preferred: TextButton?

			if prefer then
				for _, v in Options:GetChildren() do
					if v:IsA("TextButton") and v.Visible and string.find(v.Text, prefer, 1, true) then
						preferred = v
						break
					end
				end
			end

			if preferred then
				option = preferred
				picked = true
			else
				for _, v in Options:GetChildren() do
					if v:IsA("TextButton") and v.Visible and string.find(v.Text, "Cancel", 1, true) then
						found_cancel = true
						option = v
						break
					end
				end
			end

			if not found_cancel and not preferred then
				const new_option = if Options.Option3.Visible
					then Options.Option3
					elseif Options.Option2.Visible then Options.Option2
					else nil

				if new_option then
					option = new_option
				end
			end

			const conns = getconnections(option.MouseButton1Click)
			for _, conn in conns do
				const fn = conn.Function
				if fn then
					SecureCall(fn, Mask)
				end
			end
		else
			const conns = getconnections(Dialog.ButtonOverlay.MouseButton1Click)
			for _, conn in conns do
				const fn = conn.Function
				if fn then
					SecureCall(fn, Mask)
				end
			end
		end
	end

	return true, picked
end

return {
	Gui = Dialog,
	Run = DoDialog,
}
