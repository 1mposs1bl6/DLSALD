--- Plants in the fields which give extra items once in a while
const Types = require("@s/types")
const Config = require("@s/core/config")
const StateConfig = Config.State
const Values = Config.Values

const State = require("@s/state")
const Field = require("@s/movement/field")
const FieldAvailable = require("@s/features/field_available")

const Remotes = require("@s/remotes")
const GetPlanters = Remotes.GetPlanters

const Planters = require("@s/features/planters")
const PlantersState = Planters.State

const Harvesting = require("@s/features/planters/harvest")
const Planting = require("@s/features/planters/plant")

const Constants = require("@s/utils/constants/planters/rewards")
const FormatTime = require("@s/utils/format").FormatTime

const DAY = 86400

const by_id: { [string]: Constants.PlanterReward? } = {}
for _, list in { Constants.Rewards, Constants.Swirled, Constants.Caustic } do
	for _, reward in list do
		by_id[reward.ID] = reward
	end
end

const function GetEnabled(): { Constants.PlanterReward }
	const enabled: { Constants.PlanterReward } = {}
	if not StateConfig.planters_rewards_enabled then
		return enabled
	end

	for _, reward in Constants.Rewards do
		if Values["planters_rewards_" .. reward.ID] == true then
			table.insert(enabled, reward)
		end
	end

	if StateConfig.planters_rewards_swirled then
		for _, reward in Constants.Swirled do
			if StateConfig.planters_rewards_swirled_p[reward.Planter] then
				table.insert(enabled, reward)
			end
		end
	end

	if StateConfig.planters_rewards_caustic then
		for _, reward in Constants.Caustic do
			if StateConfig.planters_rewards_caustic_p[reward.Planter] then
				table.insert(enabled, reward)
			end
		end
	end
	return enabled
end

--- How many fields in a row are done, and the seconds until it can drop again
const function GetProgress(reward: Constants.PlanterReward): (number, number)
	const saved = PlantersState.Rewards[reward.ID]
	if not saved then
		return 0, 0
	end

	const left = if saved.Time then saved.Time + reward.Days * DAY - os.time() else 0
	return saved.Step, math.max(left, 0)
end

const function get_reward(planter: Types.Planter): Constants.PlanterReward?
	const id = PlantersState.RewardPlanters[planter.Type]
	const reward = if id then by_id[id] else nil
	if not reward then
		return nil
	end

	--it could have been harvested and planted somewhere else since then
	const step = GetProgress(reward)
	return if Field.Find(planter.Pos) == reward.Fields[step + 1] then reward else nil
end

const function IsForRewards(planter: Types.Planter): boolean
	return StateConfig.planters_rewards_enabled and get_reward(planter) ~= nil
end

const function advance(reward: Constants.PlanterReward)
	const step = GetProgress(reward) + 1
	const done = step >= #reward.Fields

	PlantersState.Rewards[reward.ID] = {
		Step = if done then 0 else step,
		Time = if done then os.time() else nil,
	}

	const console = assert(State.Console)
	if done then
		console.Log(`{reward.Planter}: {reward.Name} done, next time in {reward.Days} days`)
	else
		console.Log(`{reward.Planter}: field {step} of {#reward.Fields} for {reward.Name} done`)
	end
end

const function Harvest(): boolean
	if not StateConfig.planters_rewards_enabled then
		return false
	end

	for _, planter in GetPlanters() do
		const reward = if planter.GrowthPercent >= 1 then get_reward(planter) else nil

		if reward and Harvesting.Harvest(planter) then
			PlantersState.RewardPlanters[planter.Type] = nil
			advance(reward)
			Planters.SaveState()
			return true
		end
	end
	return false
end

--- Returns false if it was cancelled or couldn't be planted
const function Plant(): boolean
	for _, reward in GetEnabled() do
		if not Planting.CanPlant() then
			return true
		end

		const step, left = GetProgress(reward)
		const field = reward.Fields[step + 1]
		if left > 0 or not field or not FieldAvailable(field) then
			continue
		end

		const planter_type = Planters.FindSpecific(reward.Planter, field)
		if not planter_type then
			continue
		end

		const number = if #reward.Fields > 1 then `, field {step + 1} of {#reward.Fields}` else ""
		if not Planting.Plant(planter_type, field, reward.Name .. number) then
			return false
		end

		PlantersState.RewardPlanters[planter_type] = reward.ID
		Planters.SaveState()
	end
	return true
end

const function PrintTimers()
	const console = assert(State.Console)
	const enabled = GetEnabled()
	if #enabled == 0 then
		console.Log("Monthly Rewards: nothing is turned on")
		return
	end

	for _, reward in enabled do
		const step, left = GetProgress(reward)
		const field = reward.Fields[step + 1] or reward.Fields[1]
		const days = math.floor(left / DAY)

		-- stylua: ignore
		const text = if left <= 0 then `next in {field} ({step + 1} of {#reward.Fields})`
			elseif days > 0 then `ready in {days}d {FormatTime(left % DAY)}`
			else `ready in {FormatTime(left)}`
		console.Log(`{reward.Name} ({reward.Planter}): {text}`)
	end
end

return {
	GetEnabled = GetEnabled,
	GetProgress = GetProgress,
	IsForRewards = IsForRewards,
	Harvest = Harvest,
	Plant = Plant,
	PrintTimers = PrintTimers,
}
