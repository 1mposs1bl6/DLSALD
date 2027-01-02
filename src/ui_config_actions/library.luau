const Types = require("@s/types")
const State = require("@s/state")
const Modals = require("@s/ui_modals")

const Config = require("@s/core/config")
const StateConfig = Config.State
const OnChange = Config.OnChange

return function(library: Types.UI)
	const function update_title(value: Config.ConfigValue?)
		library.SetTitle(if type(value) == "string" then value else nil)
	end

	OnChange("window_title", update_title)
	update_title(StateConfig.window_title)

	const function update_background(value: Config.ConfigValue?)
		if not library.SetBackground(if type(value) == "string" then value else nil) then
			const notify = assert(State.Notify)
			notify("Window Background", "Use the ID of an image on Roblox, for example 1234567890", { Type = "error" })
		end
	end

	OnChange("window_background", update_background)
	update_background(StateConfig.window_background)

	const function update_mobile_toggle(value: Config.ConfigValue?)
		library.SetMobileToggle(value == true)
	end

	OnChange("mobile_toggle", update_mobile_toggle)
	update_mobile_toggle(StateConfig.mobile_toggle)

	if StateConfig.mobile_toggle and StateConfig.start_minimized then
		library.Main.Visible = false
	end

	OnChange("duped_tokens_open", function()
		Modals.DupedTokens(library)
	end)

	OnChange("smiley_open", function()
		Modals.Smiley(library)
	end)

	OnChange("priority_tokens_open", function()
		Modals.PriorityTokens(library)
	end)

	OnChange("farm_priorities_open", function()
		Modals.FarmPriorities(library)
	end)

	OnChange("blooms_open", function()
		Modals.Blooms(library)
	end)

	OnChange("petals_open", function()
		Modals.Petals(library)
	end)

	OnChange("lobs_open", function()
		Modals.Lobs(library)
	end)

	OnChange("memorymatch_bl_open", function()
		Modals.MemoryMatch(library)
	end)

	OnChange("materials_open", function()
		Modals.Materials(library)
	end)

	OnChange("rbc_materials_open", function()
		Modals.RBCMaterials(library)
	end)

	for id, open in Modals.Amulets do
		OnChange(id .. "_open", function()
			open(library)
		end)
	end

	OnChange("bqs_buy_open", function()
		Modals.BeequipsBuy(library)
	end)

	OnChange("bqs_del_open", function()
		Modals.BeequipsDelete(library)
	end)

	OnChange("quest_bear_priority_open", function()
		Modals.BearPriority(library)
	end)

	OnChange("planters_rewards_open", function()
		Modals.PlanterRewards(library)
	end)

	OnChange("rbc_beepriority_open", function()
		Modals.RBCBees(library)
	end)

	OnChange("rbc_upgrades_open", function()
		Modals.RBCUpgrades(library)
	end)

	OnChange("sticker_stacker_open", function()
		Modals.Stickers(library, "stacker")
	end)

	OnChange("sticker_discard_open", function()
		Modals.Stickers(library, "discard")
	end)

	OnChange("changelogs_open", function()
		Modals.Changelogs(library)
	end)
end
