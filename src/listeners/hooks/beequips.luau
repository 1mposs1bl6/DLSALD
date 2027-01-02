--- Adds the exact potential and the possible wax results to the window of a beequip
const Config = require("@s/core/config")
const StateConfig = Config.State
const Hooks = require("@s/listeners/state").List

const Remotes = require("@s/remotes")
const Utils = require("@s/library/utils")
const Predict = require("@s/features/wax_predictor").Predict

const STARS = 5
const CHECK_INTERVAL = 0.25

type Inspector = {
	read BeequipFile: any,
	read GeneralInfoGuiBox: any,
	read Menu: { read IsOpen: boolean }?,
}

const func = Remotes.BeequipTools.InspectorSetFile
local original: (...unknown) -> ...unknown
local panel: TextLabel?
local shown = 0

const function hide()
	shown += 1
	if panel then
		panel.Visible = false
	end
end

const function get_panel(): TextLabel?
	const screen = _G.atlas
	if not screen then
		return nil
	end

	if not panel or not panel.Parent then
		const label = Instance.new("TextLabel")
		label.AnchorPoint = Vector2.new(1, 0.5)
		label.AutomaticSize = Enum.AutomaticSize.XY
		label.BackgroundColor3 = Utils.ModalBackgroundColor
		label.BackgroundTransparency = 0.1
		label.BorderSizePixel = 0
		label.Font = Enum.Font.GothamMedium
		label.Position = UDim2.new(1, -10, 0.5, 0)
		label.Size = UDim2.new()
		label.TextColor3 = Color3.new(1, 1, 1)
		label.TextSize = 14
		label.TextXAlignment = Enum.TextXAlignment.Left
		label.ZIndex = 5
		Utils.AddCorner(label, 4)
		Utils.AddPadding(label, { Left = 8, Right = 8, Top = 6, Bottom = 6 })
		label.Parent = screen
		panel = label
	end
	return panel
end

const function show_waxes(inspector: Inspector, file: any)
	shown += 1
	const id = shown
	const text = Predict(file)
	const label = if text then get_panel() else nil
	if not text or not label or id ~= shown then
		return
	end

	label.Text = `Possible wax results\n{text}`
	--the window opens right after this
	task.wait(CHECK_INTERVAL)

	while id == shown and inspector.Menu and inspector.Menu.IsOpen and StateConfig.bq_wax_predictor do
		label.Visible = true
		task.wait(CHECK_INTERVAL)
	end
	if id == shown then
		label.Visible = false
	end
end

const function on_set_file(inspector: Inspector, file: any, ...: unknown): ...unknown
	const result = table.pack(original(inspector, file, ...))

	pcall(function()
		const label = inspector.GeneralInfoGuiBox.BoxQuality.TextLabel
		const stars = string.split(label.Text, " ")[1]
		label.Text = if StateConfig.bq_real_pot and type(file.Q) == "number"
			then string.format("%s %.2f", stars, file.Q * STARS)
			else stars
	end)

	if StateConfig.bq_wax_predictor then
		task.spawn(show_waxes, inspector, file)
	else
		hide()
	end
	return table.unpack(result, 1, result.n)
end

if func then
	original = hookfunction(func, newcclosure(on_set_file)) :: any
	Hooks[func] = true
end
return nil
