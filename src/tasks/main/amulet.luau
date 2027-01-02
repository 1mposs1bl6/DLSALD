const Manager = require("@s/core/manager")
const Config = require("@s/core/config")
const StateConfig = Config.State
const AmuletOffer = require("@s/features/amulet_offer")
const Constants = require("@s/utils/constants/amulets")

Manager.Add("amulet", function()
	AmuletOffer.Answer(StateConfig.rbc_enabled)
	return true
end)

for _, kind in Constants.List do
	Config.OnChange(kind.ID, AmuletOffer.Retry)
	Config.OnChange(kind.ID .. "_old", AmuletOffer.Retry)
end

Manager.EnabledTasks.amulet = true
return nil
