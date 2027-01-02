-- Based on the Robo Bear Challenge task by amer6767 in Chris12089/atlasbss#46 (AGPL-3.0-only)
const Types = require("@s/types")
const StateConfig = require("@s/core/config").State
const Values = require("@s/core/config").Values

const Field = require("@s/movement/field")
const FieldNames = Field.FieldNames
const BestField = require("@s/features/best_field")

const Remotes = require("@s/remotes")
const UpgradePrefix = require("@s/utils/constants/rbc_upgrades").ConfigPrefix

export type RBCPhase = "Quest" | "Bee" | "Upgrade" | "End"

export type RBCState = {
	--- The step the challenge window is waiting on
	Phase: RBCPhase?,
	--- os.clock() of when the game last showed the step
	PhaseTime: number,
	--- When the menus task picked the option which opens the window
	PickedTime: number,
	Options: { any },

	QuestRerolls: number,
	BeeRerolls: number,
	UpgradeRerolls: number,
	--- Upgrades bought this round
	Bought: { [string]: boolean? },
}

--- Start of the texts of the dialog options
const OPTIONS = {
	Start = "Spend 1 Robo Pass",
	Round = "Start Round",
}

const State: RBCState = {
	PhaseTime = 0,
	PickedTime = -math.huge,
	Options = {},

	QuestRerolls = 0,
	BeeRerolls = 0,
	UpgradeRerolls = 0,
	Bought = {},
}

const function SetPhase(phase: RBCPhase?, options: { any }?)
	State.Phase = phase
	State.PhaseTime = os.clock()
	State.PickedTime = -math.huge
	State.Options = options or {}
end

const function ResetRound()
	State.BeeRerolls = 0
	State.UpgradeRerolls = 0
	table.clear(State.Bought)
end

const function GetChallenge(data: Types.ClientStatCache): Types.RBCChallenge?
	const log = data.RoboChallenges
	return if log then log.ActiveChallenge else nil
end

const function IsRunning(challenge: Types.RBCChallenge): boolean
	const state = challenge.RoundState
	return state ~= nil and state ~= false and state ~= "Complete" and state ~= "Lost"
end

--- Option to pick if their dialog is already open, for example if the player opened it
const function GetOpenOption(data: Types.ClientStatCache): string?
	if not StateConfig.rbc_enabled then
		return nil
	end

	const challenge = GetChallenge(data)
	if challenge then
		return if IsRunning(challenge) then nil else OPTIONS.Round
	end
	return if (data.Eggs.RoboPass or 0) > 0 then OPTIONS.Start else nil
end

--- The round being played or the next one if it's finished
const function GetRound(challenge: Types.RBCChallenge): number
	return if challenge.RoundState == "Complete" then challenge.Round + 1 else challenge.Round
end

const function matches_preset(quest: Types.RBCQuest): boolean
	const preset = StateConfig.rbc_preset
	for _, v in quest.Tasks do
		if v.Color == preset or v.Zone and BestField.GetColor(v.Zone) == preset then
			return true
		end
	end
	return false
end

const function get_quest_score(quest: Types.RBCQuest, round: number): number
	const highest_cogs = StateConfig.rbc_highest_cog and round <= StateConfig.rbc_cog_max_round
	const reward = quest.Reward or 0
	local score = if highest_cogs then reward else reward / 100

	for _, v in quest.Tasks do
		if v.Zone and not FieldNames[v.Zone] then
			--locked field or the ant challenge
			score -= 1000
		elseif v.Type == "Convert Pollen" then
			if not StateConfig.convert_honey or highest_cogs and not StateConfig.rbc_cog_convert then
				score -= 500
			end
		elseif v.Type == "Collect Goo" and StateConfig.rbc_goo_method == "Passive" then
			--hard to finish without gumdrops
			score -= 200
		end
	end

	if not highest_cogs and matches_preset(quest) then
		score += 100
	end
	return score
end

const function ChooseQuest(quests: { Types.RBCQuest }, round: number): number?
	local best: number?
	local best_score = -math.huge

	for i, quest in quests do
		const score = get_quest_score(quest, round)
		if score > best_score then
			best = i
			best_score = score
		end
	end
	return best
end

const function ShouldRerollQuest(quests: { Types.RBCQuest }, round: number): boolean
	if
		not StateConfig.rbc_reroll_quests
		or round < StateConfig.rbc_reroll_quests_min
		or State.QuestRerolls <= 0
		or #quests == 0
	then
		return false
	end

	for _, quest in quests do
		if matches_preset(quest) then
			return false
		end
	end
	return true
end

--- True if there's a Digital Bee in the hive which isn't active yet
const function has_unused_digital(data: Types.ClientStatCache, challenge: Types.RBCChallenge): boolean
	local count = 0
	for _, column in data.Honeycomb or {} do
		for _, bee in column :: any do
			if bee.Type == "Digital" then
				count += 1
			end
		end
	end

	for x, column in challenge.ActiveBees or {} do
		for y in column do
			const bee = Remotes.StatTools.GetBeeFile(data, x, y)
			if bee and bee.Type == "Digital" then
				count -= 1
			end
		end
	end
	return count > 0
end

--- Returns the bee to pick and if it should reroll instead
const function ChooseBee(
	options: { Types.RBCBeeOption },
	data: Types.ClientStatCache,
	challenge: Types.RBCChallenge
): (number?, boolean)
	const preset = StateConfig.rbc_preset
	local best: number?
	local best_score = -math.huge
	local wanted = false

	for i, option in options do
		const bee = Remotes.StatTools.GetBeeFile(data, option[1], option[2])
		if not bee then
			continue
		elseif bee.Type == "Digital" then
			return i, false
		end

		const bee_type = Remotes.BeeTypes:Get(bee.Type)
		const color = if bee_type then bee_type.ColorType else nil
		local score = (if color == preset then 1000 elseif not color or color == "White" then 500 else 0) + bee.Lvl

		--selected in Configure Bee Priority
		const id = `rbc_bee_{string.lower(bee.Type)}`
		const priority = Values[id .. "_prio"]
		if Values[id] == true then
			score += 10000 * if type(priority) == "number" then priority else 1
			wanted = true
		end

		if score > best_score then
			best = i
			best_score = score
		end
	end

	const reroll = StateConfig.rbc_reroll_bees
		and not wanted
		and State.BeeRerolls < StateConfig.rbc_reroll_bees_max
		and (data.Eggs.Cog or 0) >= Remotes.RBCConstants.GetBeeRerollCost(
			math.max(State.BeeRerolls, challenge.RoundBeeRerolls or 0),
			challenge.Round
		)
		and has_unused_digital(data, challenge)

	return best, reroll
end

const RARITIES: { [string]: number? } = { Common = 1, Rare = 2, Epic = 3, Legendary = 4 }

const function get_upgrade_score(name: string, level: number, round: number): number
	if StateConfig.rbc_homepage and name == "Homepage" and level < StateConfig.rbc_homepage_min then
		return 1000
	end

	const upgrade = Remotes.RBCUpgrades.GetUpgrades()[name]
	if not upgrade or upgrade.MaxStacks and level >= upgrade.MaxStacks then
		return 0
	end

	const id = UpgradePrefix(name)
	if StateConfig.rbc_upgrades and Values[id] == true then
		const max = Values[id .. "_max"]
		const skip = Values[id .. "_bl"]

		if type(max) == "number" and level >= max or type(skip) == "table" and skip[`Round {round}`] then
			return 0
		end
		return (if Values[id .. "_prio"] == true then 500 else 10) + (RARITIES[upgrade.Rarity or ""] or 0)
	end

	local score = 0
	if StateConfig.rbc_cog_upgrades then
		for _, mod in upgrade.BuffMods or {} do
			const value = mod.Value or mod.MinValue or 0
			if mod.Type == "CogsPerRound" and value > 0 then
				score = math.max(score, 100 + value)
			elseif mod.Type == "RBCMonetize" then
				score = math.max(score, 101)
			end
		end
	end
	return score
end

const function ChooseUpgrade(
	options: { Types.RBCUpgradeOption | string },
	data: Types.ClientStatCache,
	challenge: Types.RBCChallenge
): number?
	const cogs = data.Eggs.Cog or 0
	const levels: { [string]: number? } = {}
	local best: number?
	local best_score = 0

	for _, v in challenge.ActiveUpgrades or {} do
		levels[v[1]] = v[2]
	end

	for i, option in options do
		--bought slots are "None"
		if type(option) ~= "table" or State.Bought[option[1]] or option[2] > cogs then
			continue
		end

		const score = get_upgrade_score(option[1], levels[option[1]] or 0, challenge.Round)
		if score > best_score then
			best = i
			best_score = score
		end
	end
	return best
end

const function ShouldRerollUpgrades(data: Types.ClientStatCache, challenge: Types.RBCChallenge): boolean
	return StateConfig.rbc_reroll_upgrades
		and next(State.Bought) ~= nil
		and State.UpgradeRerolls < StateConfig.rbc_reroll_upgrades_max
		and (data.Eggs.Cog or 0)
			>= Remotes.RBCConstants.GetUpgradeRerollCost(
				math.max(State.UpgradeRerolls, challenge.RoundUpgradeRerolls or 0),
				challenge.Round
			)
end

const function get_color_field(color: string): string?
	const selected = Values[`rbc_best_{string.lower(color)}_field`]
	return BestField.GetByColor(color, if type(selected) == "string" then selected else nil)
end

--- The field for the first unfinished task
const function GetField(quest: Types.RBCQuest?, progress: { [number]: { number } }): string
	local color: string?

	for i, v in if quest then quest.Tasks else {} do
		if progress[i] and progress[i][1] >= 1 then
			continue
		elseif v.Zone and FieldNames[v.Zone] then
			return v.Zone
		end
		color = color or v.Color
	end

	return color and get_color_field(color) or get_color_field(StateConfig.rbc_preset) or StateConfig.field
end

const function IsComplete(quest: Types.RBCQuest?, progress: { [number]: { number } }): boolean
	if not quest or #quest.Tasks == 0 then
		return false
	end

	for i in quest.Tasks do
		if not progress[i] or progress[i][1] < 1 then
			return false
		end
	end
	return true
end

return {
	State = State,
	SetPhase = SetPhase,
	ResetRound = ResetRound,

	OPTIONS = OPTIONS,
	GetOpenOption = GetOpenOption,

	GetChallenge = GetChallenge,
	IsRunning = IsRunning,
	GetRound = GetRound,

	ChooseQuest = ChooseQuest,
	ShouldRerollQuest = ShouldRerollQuest,
	ChooseBee = ChooseBee,
	ChooseUpgrade = ChooseUpgrade,
	ShouldRerollUpgrades = ShouldRerollUpgrades,

	GetField = GetField,
	IsComplete = IsComplete,
}
