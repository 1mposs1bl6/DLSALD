const Types = require("@s/types")
const Config = require("@s/core/config")

const CreateModal = require("@s/library/elements/modal")
const CreateSlider = require("@s/library/elements/slider")
const CreateSwitch = require("@s/library/elements/switch")
const CreateDropdown = require("@s/library/elements/dropdown")
const CreateLabel = require("@s/library/elements/label")

const AddListLayout = require("@s/library/utils").AddListLayout

const GAP = 4

const function set_value(id: string, value: Types.ConfigValue, silent: boolean?)
	Config.Set(id, value, silent)
end

const function create(parent: Frame, item: Types.SchemaItem)
	const kind = item.Kind
	local instance: GuiObject?

	if kind == "switch" then
		const saved = Config.Values[item.ID]
		instance = CreateSwitch(parent, item.Title, item.ID, saved == true, set_value, item.Options)
	elseif kind == "slider" then
		const saved = Config.Values[item.ID]
		const initial = if type(saved) == "number" then saved else item.Default or item.Min
		instance = CreateSlider(parent, item.Title, item.ID, item.Min, item.Max, initial, set_value, item.Options)
	elseif kind == "dropdown" then
		const saved = Config.Values[item.ID]
		instance = CreateDropdown(parent, item.Title, item.ID, item.Values, saved, set_value, item.Options)
	end

	if instance then
		--an indented dropdown is moved by the width of its arrow
		instance.Size = UDim2.new(1, if kind == "dropdown" then -22 else 0, 0, 20)
	end
end

--- A long list of switches. The other settings of a folder are only made while its first switch is on,
--- because making all of them at once freezes slow devices.
return function(schema: Types.SchemaTab, note: string)
	local modal_instance: Frame?

	return function(library: Types.UI)
		if modal_instance then
			modal_instance:Destroy()
			modal_instance = nil
			return
		end

		const modal = CreateModal(library.Screen, library.Main, schema.Title)
		modal_instance = modal.Instance

		const box = modal.Box
		const search = box.TextBox

		const label = CreateLabel(box, note)
		label.AutomaticSize = Enum.AutomaticSize.Y
		label.Size = UDim2.new(1, -20, 0, 0)
		label.TextWrapped = true

		const groups: { [Frame]: string } = {}
		const unsubscribes: { () -> () } = {}

		for _, folder in schema.Children do
			const children = (folder :: Types.SchemaFolder).Children
			const first = if children then children[1] else nil

			if not children or not first or first.Kind ~= "switch" then
				continue
			end

			const group = Instance.new("Frame")
			group.AutomaticSize = Enum.AutomaticSize.Y
			group.BackgroundTransparency = 1
			group.Size = UDim2.new(1, -20, 0, 0)
			AddListLayout(group, GAP)

			create(group, first)
			groups[group] = string.lower(folder.Title)

			local details: Frame?

			const function update(enabled: unknown)
				if enabled ~= true then
					if details then
						details:Destroy()
						details = nil
					end
				elseif not details then
					const frame = Instance.new("Frame")
					details = frame

					frame.AutomaticSize = Enum.AutomaticSize.Y
					frame.BackgroundTransparency = 1
					frame.LayoutOrder = 1
					frame.Size = UDim2.new(1, 0, 0, 0)
					AddListLayout(frame, GAP)

					for i = 2, #children do
						const item = children[i]
						if item then
							create(frame, item)
						end
					end
					frame.Parent = group
				end
			end

			update(Config.Values[first.ID])
			table.insert(unsubscribes, Config.Subscribe(first.ID, update))
			group.Parent = box
		end

		search:GetPropertyChangedSignal("Text"):Connect(function()
			const text = string.lower(search.Text)
			for group, name in groups do
				group.Visible = string.find(name, text, 1, true) ~= nil
			end
		end)

		modal.Instance.Destroying:Once(function()
			modal_instance = nil
			for _, unsubscribe in unsubscribes do
				unsubscribe()
			end
		end)
	end
end
