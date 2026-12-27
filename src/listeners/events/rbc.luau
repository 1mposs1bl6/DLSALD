const Types = require("@s/types")
const Listeners = require("@s/core/listeners")
const CancelTask1 = require("@s/core/manager").CancelTask1
const StateConfig = require("@s/core/config").State

const Remotes = require("@s/remotes")
const Events = Remotes.Events
const RBC = require("@s/features/rbc")

--- Stops the current task so the challenge is handled right away
const function set_phase(phase: Types.RBCPhase?, options: { any }?)
	RBC.SetPhase(phase, options)
	if StateConfig.rbc_enabled then
		CancelTask1("rbc")
	end
end

const function on_quest_select(quests: { Types.RBCQuest }, max_rerolls: number?)
	const challenge = RBC.GetChallenge(Remotes.Cache())
	const used = if challenge then challenge.QuestRerolls or 0 else 0

	RBC.ResetRound()
	RBC.State.QuestRerolls = math.floor((max_rerolls or 0) - used + 0.25)
	set_phase("Quest", quests)
end

--these are always connected so the step is known if it's enabled in the middle of a challenge
-- stylua: ignore
return function()
	Listeners.Add("rbc_quest", Events.RoboBearQuestSelect.OnClientEvent:Connect(on_quest_select))
	Listeners.Add("rbc_bee", Events.RoboBearBeeSelect.OnClientEvent:Connect(function(bees)
		set_phase("Bee", bees)
	end))
	Listeners.Add("rbc_upgrade", Events.RoboBearUpgradeSelect.OnClientEvent:Connect(function(upgrades)
		set_phase("Upgrade", upgrades)
	end))

	Listeners.Add("rbc_start", Events.RoboBearRoundStart.OnClientEvent:Connect(function() set_phase(nil) end))
	Listeners.Add("rbc_round_end", Events.RoboBearRoundEnd.OnClientEvent:Connect(function() set_phase(nil) end))
	Listeners.Add("rbc_end", Events.RoboBearChallengeEnd.OnClientEvent:Connect(function() set_phase("End") end))
end
