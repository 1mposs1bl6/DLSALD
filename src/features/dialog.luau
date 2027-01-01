const State = require("@s/state")
const Context = State.Context

const Services = require("@s/services")
const RunService = Services.RunService
const Player = Services.LocalPlayer

const ScreenGui = Player.PlayerGui.ScreenGui
const Dialog = ScreenGui.NPC
const Options = Dialog.OptionFrame

const SecureCall = require("@s/remotes/secure_call")
const Mask = Player.PlayerGui.Camera.Controllers.NPC

const DIALOG_STALL_TIMEOUT = 10

--the game shows the options before it fills in their text, and ignores clicks for the first 0.2 seconds
const OPTIONS_DELAY = 0.3
--another option is only picked if the wanted one isn't there after this
const PREFER_DELAY = 2
--if clicking didn't change anything for this long, it's done the other way
const CLICK_TIMEOUT = 1

--- What happened in the last dialog, to explain why an option couldn't be picked
const Last: {
	--- Texts of the options when the wanted one couldn't be picked
	Answers: string?,
	Error: string?,
} = {}

const function find_option(text: string): TextButton?
	const wanted = string.lower(text)
	for _, v in Options:GetChildren() do
		if v:IsA("TextButton") and v.Visible and string.find(string.lower(v.Text), wanted, 1, true) then
			return v
		end
	end
	return nil
end

const function get_answers(): string
	const answers: { string } = {}
	for _, option in { Options.Option1, Options.Option2, Options.Option3 } do
		if option.Visible then
			table.insert(answers, `"{string.match(option.Text, "%w.*") or option.Text}"`)
		end
	end
	return table.concat(answers, ", ")
end

--- An error in here would leave the dialog open, and then it would be closed with "Cancel"
const function click(button: GuiButton, fire: boolean)
	if fire then
		pcall(firesignal, button.MouseButton1Click)
		return
	end

	for _, conn in getconnections(button.MouseButton1Click) do
		const fn = conn.Function
		if fn then
			const ok, message = pcall(SecureCall, fn, Mask)
			if not ok then
				Last.Error = tostring(message)
			end
		end
	end
end

--- Name of the npc we're talking to, even if the game shows it in another language
const function GetNpcName(): string?
	const active = Mask:FindFirstChild("ActiveNPC")
	const npc = if active and active:IsA("ObjectValue") then active.Value else nil
	const value = if npc then npc:FindFirstChild("NPC") else nil
	return if value and value:IsA("StringValue") then value.Value else nil
end

--- `prefer`: picks the option containing this text when it's available
--- The second result is true if that option was picked
const function DoDialog(prefer: string?): (boolean, boolean)
	Last.Answers = nil
	Last.Error = nil

	local picked = false
	local pressed = false
	local last_text = Dialog.TextBox.Text
	local last_options = Options.Visible
	local last_change = os.clock()
	local next_fire = math.huge

	const question = ScreenGui:FindFirstChild("QuestionBox")

	while Dialog.Visible and RunService.Heartbeat:Wait() do
		if pressed and not Options.Visible then
			picked = true
		end

		if Context.Cancelled then
			return false, picked
		end

		const now = os.clock()
		const text = Dialog.TextBox.Text
		const options_visible = Options.Visible

		if text ~= last_text or options_visible ~= last_options then
			last_text = text
			last_options = options_visible
			last_change = now
			next_fire = math.huge
		elseif now - last_change >= DIALOG_STALL_TIMEOUT then
			const console = assert(State.Console)
			console.Warn("NPC dialog stalled")
			return false, picked
		end

		local button: GuiButton = Dialog.ButtonOverlay
		pressed = false

		if options_visible then
			const waited = now - last_change

			--the last click opened a window which asks if we're sure
			if waited < OPTIONS_DELAY or question and question:IsA("GuiObject") and question.Visible then
				continue
			end

			const preferred = if prefer then find_option(prefer) else nil

			--options which can't be used right now are transparent, the game ignores clicks on them
			if preferred and preferred.TextTransparency < 0.5 then
				button = preferred
				pressed = true
			elseif prefer and waited < PREFER_DELAY then
				continue
			else
				if prefer then
					Last.Answers = get_answers()
				end

				--presents are asked for first, "Talk to" shows the normal options after that
				button = (if prefer then find_option("Talk to") else nil)
					or find_option("Cancel")
					or if Options.Option3.Visible
						then Options.Option3
						elseif Options.Option2.Visible then Options.Option2
						else Options.Option1
			end
		end

		if next_fire == math.huge then
			next_fire = now + CLICK_TIMEOUT
		end

		const fire = now >= next_fire
		if fire then
			next_fire = now + CLICK_TIMEOUT
		end
		click(button, fire)

		if pressed and not Options.Visible then
			picked = true
			pressed = false
		end
	end

	return true, picked or pressed
end

return {
	Gui = Dialog,
	Last = Last,
	GetNpcName = GetNpcName,
	Run = DoDialog,
}
