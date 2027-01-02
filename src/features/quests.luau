const Types = require("@s/types")
const StateConfig = require("@s/core/config").State
const FieldNames = require("@s/movement/field").FieldNames
const Items = require("@s/listeners/state").Items

const SecureCall = require("@s/remotes/secure_call")
const ReplicatedStorage = require("@s/services").ReplicatedStorage

const Remotes = require("@s/remotes")
const Cache = Remotes.Cache
const IsPicked = require("@s/features/xmas_quests").IsPicked
const Config = require("@s/core/config")
const Bears = require("@s/utils/constants/bear_priority")

export type QuestData = {
	Title: string,
	Description: string,
	Theme: string?,

	Type: string,
	Progress: { number }?,
	Amount: number?,
	NPC: string?,
	Field: string?,
	Color: string?,
	Type2: string?,
	Tool: string?,
	MonsterType: string?,
	Toy: string?,
	Planter: string?,
	Item: string?,
	NectarType: string?,
	Level: number?,
	Anomaly: Types.AnomalyName?,
}

export type ManualQuest = {
	Title: string,
	Description: string,
}

export type StateQuests = {
	List: { QuestData },
	Priority: { QuestData },
	Planters: { QuestData },
	Puffshrooms: { QuestData },
	--- True while a quest needs lobs to be caught
	Lobs: boolean,
	--- Anomalies which a quest needs to be played
	Anomalies: { [Types.AnomalyName]: boolean? },
	--- Active tasks which are switched off or can't be automated
	Manual: { ManualQuest },

	Current: QuestData?,
	Tasks: {
		DupedTokens: boolean?,
		Petals: boolean?,
		--- Petals which the quests need, "Any" for all of them
		Blooms: { [string]: boolean? }?,
	},
}

const REFRESH_INTERVAL = 0.25
local last_refresh = 0

const StateQuests: StateQuests = {
	List = {},
	Priority = {},
	Planters = {},
	Puffshrooms = {},
	Lobs = false,
	Anomalies = {},
	Manual = {},
	Tasks = {},
}

--items that drop while farming, mapped to the field which drops them the most (true = any field)
const PASSIVE_ITEMS: { [string]: (string | boolean)? } = {
	Snowflake = true,
	Treat = true,
	Gumdrops = true,
	MoonCharm = true,
	GingerbreadBear = true,

	Strawberry = "Strawberry Field",
	Blueberry = "Blue Flower Field",
	SunflowerSeed = "Sunflower Field",
	Pineapple = "Pineapple Patch",
}

--second part of the RuneAnomalies tags
const ANOMALY_TAGS: { [string]: Types.AnomalyName? } = {
	BramblesDefeated = "Brambles",
	TenaciousBramblesDefeated = "Brambles",
	RosebudReachedLevel = "Brambles",
	SunflowerBeamsLevelUps = "Beams",
	SunflowerBeamsReachedLevel = "Beams",
	BambooShootsGrown = "Bamboo",
}

const PASSIVE_TOKENS: { [string]: boolean? } = {
	Ability = true,
	Honey = true,
	Leaves = true,
	Snowflake = true,
	Treat = true,
}

--- For tags like "In Clover Field" and "Honey In Sunflower Field"
const function get_token_field(tag: string?): string?
	const field = if tag then string.match(tag, "^In (.+)$") or string.match(tag, "^Honey In (.+)$") else nil
	return if field and FieldNames[field] then field else nil
end

--- For tags like "Lob", "Red Bomb Lob" and "Honey Gift+ Lob"
const function wants_lobs(task_info: any): boolean
	const tag, tags = task_info.Tag, task_info.Tags

	if type(tags) == "table" then
		for _, v in tags do
			if string.sub(v, -4) ~= " Lob" then
				return false
			end
		end
		return #tags > 0
	end
	return tag == "Lob" or tag == "BubblegumGrenadeLobsCaught"
end

const function IsEnabled(): boolean
	return StateConfig.quest_enabled or StateConfig.quest_xmas_all
end

const function npc_enabled(npc: string, repeatable: boolean, theme: string?): boolean?
	if theme == "Xmas" and StateConfig.quest_xmas_all then
		return true
	elseif not StateConfig.quest_enabled then
		return false
	end

	return npc == "Black Bear" and not repeatable and StateConfig.quest_blackbear
		or npc == "Mother Bear" and StateConfig.quest_motherbear
		or npc == "Panda Bear" and StateConfig.quest_pandabear
		or npc == "Science Bear" and StateConfig.quest_sciencebear
		or npc == "Dapper Bear" and StateConfig.quest_dapperbear
		or npc == "Onett" and StateConfig.quest_onett
		or npc == "Spirit Bear" and StateConfig.quest_spiritbear
		or npc == "Black Bear" and repeatable and StateConfig.quest_blackbear2
		or npc == "Brown Bear" and StateConfig.quest_brownbear
		or npc == "Bucko Bee" and StateConfig.quest_buckobee
		or npc == "Riley Bee" and StateConfig.quest_rileybee
		or npc == "Honey Bee" and StateConfig.quest_honeybee
		or npc == "Polar Bear" and StateConfig.quest_polarbear
		--or npc == "Stick Bug" and StateConfig.quest_stickbug
		or string.find(npc, "Gummy Bear", 1, true) and StateConfig.quest_gummybear
		or string.find(npc, "Bee Bear", 1, true) and StateConfig.quest_beebear
end

const function get_quest_type(task_info: Types.QuestTask): string?
	if task_info.Type == "Collect Pollen" then
		if task_info.Zone == "Ant Field" then
			return StateConfig.quest_ants and "Ant" or nil
		else
			return if StateConfig.quest_pollen then "Farm" else nil
		end
	elseif task_info.Type == "Collect Goo" then
		if task_info.Zone == "Ant Field" then
			return StateConfig.quest_ants and "Ant" or nil
		else
			return if StateConfig.quest_goo then "Goo" else nil
		end
	elseif task_info.Type == "Defeat Monsters" then
		if string.find(task_info.MonsterType, "Ant", 1, true) then
			return StateConfig.quest_ants and "Ant" or nil
		else
			return if StateConfig.quest_mobs then "Mob" else nil
		end
	elseif StateConfig.quest_lobs and wants_lobs(task_info) then
		return "Lob"
	elseif task_info.Type == "Collect Tokens" then
		if StateConfig.quest_duped_tokens and task_info.Tag == "Duped Ability" then
			return "Duped"
		elseif StateConfig.quest_rage_tokens and task_info.Tag == "Rage" then
			return "Rage"
		elseif StateConfig.quest_planters and task_info.Tag and string.find(task_info.Tag, "Planter", 1, true) then
			return "Planter Tokens"
		elseif
			StateConfig.quest_passive
			and not task_info.Tags
			and (not task_info.Tag or PASSIVE_TOKENS[task_info.Tag] or get_token_field(task_info.Tag))
		then
			return "Passive"
		end
	elseif task_info.Type == "Make Honey" or task_info.Type == "Convert Pollen" then
		return if StateConfig.quest_passive then "Passive" else nil
	elseif task_info.Type == "Give Presents" then
		--done by the claim_quests task
		return if StateConfig.quest_presents then "Present" else nil
	elseif task_info.Type == "Feed Treats" then
		return if StateConfig.quest_feed_bees then "Feed" else nil
	elseif task_info.Type == "Use Toy" then
		--cannons have no cooldown and only launch you
		return if StateConfig.quest_toys and not string.find(task_info.Toy, "Cannon", 1, true) then "Toy" else nil
	elseif task_info.Type == "Match Pairs" then
		return if StateConfig.quest_memory_match then "Match" else nil
	elseif task_info.Type == "Donate To Wind Shrine" then
		return if StateConfig.quest_windshrine then "Donate" else nil
	elseif task_info.Type == "Craft Ingredients" then
		return if StateConfig.quest_craft then "Craft" else nil
	elseif task_info.Type == "Share Jelly Beans" then
		return if StateConfig.quest_share_beans then "Share" else nil
	elseif task_info.Type == "Defeat Puffshrooms" then
		return if StateConfig.quest_puffs then "Puffshrooms" else nil
	elseif task_info.Type == "Have Total" then
		const tag = task_info.Tag
		if type(tag) ~= "table" then
			return nil
		elseif tag[1] == "Petals" and tag[2] == "Caught" then
			return if StateConfig.quest_petals or StateConfig.quest_near_blooms then "Petals" else nil
		elseif tag[1] == "RuneAnomalies" and tag[2] == "Activated" then
			return if StateConfig.quest_runes then "Rune" else nil
		elseif tag[1] == "RuneAnomalies" and ANOMALY_TAGS[tag[2]] then
			return if StateConfig.quest_anomalies then "Anomaly" else nil
		end
	elseif task_info.Type == "Use Items" then
		if task_info.Item == "RoyalJelly" then
			return if StateConfig.quest_rj then "RJ" else nil
		else
			return if StateConfig.quest_items then "Items" else nil
		end
	elseif task_info.Type == "Have Bees" then
		return if StateConfig.quest_level_bees and task_info.Level then "Level" else nil
	elseif task_info.Type == "Collect Items" then
		if task_info.Source then
			return if StateConfig.quest_planters and task_info.Source == "Planter" then "Planter Items" else nil
		end
		return if StateConfig.quest_passive and PASSIVE_ITEMS[task_info.Item] then "Passive" else nil
	elseif task_info.Type == "Collect Nectar" then
		return if StateConfig.quest_planters and task_info.NectarType then "Planter Nectar" else nil
	end

	return nil
end

--- 0 if its quests aren't prioritised
const function GetBearPriority(npc: string?): number
	if npc and StateConfig.quest_bear_priority then
		for _, bear in Bears do
			--there are more Bee Bears and Gummy Bears
			if string.find(npc, bear.Name, 1, true) then
				const id = "quest_bear_prio_" .. bear.ID
				const level = Config.Values[id .. "_level"]
				return if Config.Values[id] ~= true then 0 elseif type(level) == "number" then level else 5
			end
		end
	end
	return 0
end

const function is_current(quest: QuestData): boolean
	const current = StateQuests.Current
	return current ~= nil and quest.Title == current.Title and quest.Description == current.Description
end

const function get_score(quest: QuestData): number
	local score = 0

	if quest.Type == "Duped" then
		score += 20
	elseif quest.Type2 == "Field" then
		score += 2
	elseif quest.Type2 == "Color" then
		score += 1
	end

	if quest.Type == "Goo" then
		score += 5
	end

	if StateConfig.quest_xmas_prio and quest.Theme == "Xmas" then
		score += 10
	end

	return score
end

const function compare(a: QuestData, b: QuestData): boolean
	--finish the current quest first
	const current_a, current_b = is_current(a), is_current(b)
	if current_a ~= current_b then
		return current_a
	end

	const bear_a, bear_b = GetBearPriority(a.NPC), GetBearPriority(b.NPC)
	if bear_a ~= bear_b then
		return bear_a > bear_b
	end

	const score_a, score_b = get_score(a), get_score(b)
	if score_a ~= score_b then
		return score_a > score_b
	end

	return (a.Amount or math.huge) < (b.Amount or math.huge)
end

const function Refresh()
	if os.clock() - last_refresh < REFRESH_INTERVAL then
		return
	end

	const data = Cache()
	const list, priority = StateQuests.List, StateQuests.Priority
	const planters, puffshrooms = StateQuests.Planters, StateQuests.Puffshrooms
	const manual = StateQuests.Manual

	StateQuests.Lobs = false
	table.clear(StateQuests.Anomalies)
	table.clear(manual)
	table.clear(list)
	table.clear(priority)
	table.clear(planters)
	table.clear(puffshrooms)

	for _, v in data.Quests.Active do
		const quest_data = Remotes.QuestData[v.Name]

		if
			quest_data
			and quest_data.NPC
			and not quest_data.Hidden
			and (quest_data.Theme ~= "Xmas" or StateConfig.quest_xmas or StateConfig.quest_xmas_all)
			and npc_enabled(quest_data.NPC, quest_data.Repeatable, quest_data.Theme)
			and IsPicked(quest_data)
		then
			local tasks = quest_data.Tasks
			const progress = Remotes.QuestProgress(tasks, data, v.StartValues, quest_data.Name)

			if type(tasks) == "function" then
				tasks = SecureCall(tasks, ReplicatedStorage.Quests, data)
			end

			if type(tasks) == "table" then
				for i, task_prog in progress do
					if task_prog[1] >= 1 then
						continue
					end

					const task_info = tasks[i]
					const quest_type = get_quest_type(task_info)

					local description = task_info.Description
					if type(description) == "function" then
						description = SecureCall(description, ReplicatedStorage.Gui.QuestMenu.QuestMenuData, data)
					end
					if type(description) ~= "string" then
						continue
					end

					local display_name = quest_data.DisplayName
					if display_name then
						if type(display_name) == "function" then
							display_name = SecureCall(display_name, ReplicatedStorage.Gui.QuestMenu.QuestMenuData, data)
						end
						if type(display_name) ~= "string" then
							continue
						end
					end

					if not quest_type then
						table.insert(manual, {
							Title = display_name or quest_data.Name,
							Description = description,
						})
						continue
					end

					const quest: QuestData = {
						Type = quest_type,
						Title = display_name or quest_data.Name,
						Description = description,
						Theme = quest_data.Theme,
						NPC = quest_data.NPC,
					}

					if quest_type == "Farm" or quest_type == "Goo" then
						if StateConfig.quest_tools and task_info.Tag then
							const collector = Remotes.Collectors[task_info.Tag]
							if not collector or collector.Restricted then
								table.insert(manual, { Title = quest.Title, Description = description })
								continue
							end

							quest.Type = "Tool"
							quest.Tool = task_info.Tag
							table.insert(priority, quest)
							continue
						end

						const is_zone = task_info.Zone and FieldNames[task_info.Zone] ~= nil
						const color = task_info.Color

						--needs a locked field or a specific tool
						if not is_zone and not color and (task_info.Zone or task_info.Tag) then
							table.insert(manual, { Title = quest.Title, Description = description })
							continue
						end

						local amount = task_info.Amount
						if type(amount) == "function" then
							amount = SecureCall(amount, ReplicatedStorage.Quests, data)
						end
						if type(amount) ~= "number" then
							continue
						end

						quest.Amount = amount

						if is_zone then
							quest.Type2 = "Field"
							quest.Field = task_info.Zone
						elseif color then
							quest.Type2 = "Color"
							quest.Color = color
						else
							quest.Type2 = "Any"
						end

						table.insert(list, quest)
					elseif quest_type == "Passive" then
						const item_field = if task_info.Type == "Collect Items"
							then PASSIVE_ITEMS[task_info.Item]
							else nil

						const field = if type(item_field) == "string"
							then item_field
							elseif task_info.Type == "Collect Tokens" then get_token_field(task_info.Tag)
							else nil

						if field and FieldNames[field] then
							quest.Type2 = "Field"
							quest.Field = field
						else
							quest.Type2 = "Any"
						end

						table.insert(list, quest)
					elseif quest_type == "Lob" then
						StateQuests.Lobs = true
						quest.Type2 = "Any"
						table.insert(list, quest)
					elseif quest_type == "Duped" then
						const field = Items.CorruptedField
						if not field then
							continue
						end

						quest.Field = field
						table.insert(list, quest)
					elseif quest_type == "Petals" then
						const field = if (task_info.Tag[3] == "InByColor" or task_info.Tag[3] == "In")
							then task_info.Tag[4]
							else nil

						const color = if field then task_info.Tag[5] else task_info.Tag[3]

						if field and FieldNames[field] then
							quest.Field = field
							table.insert(list, quest)
						elseif not field and color then
							quest.Color = color
							table.insert(list, quest)
						end
					elseif
						quest_type == "Feed"
						or quest_type == "Items" and string.find(quest.Description, "Feed", 1, true)
					then
						if not StateConfig.quest_feed_bees then
							table.insert(manual, { Title = quest.Title, Description = description })
							continue
						end

						quest.Type = "Feed"
						quest.Item = if task_info.Type == "Use Items" then task_info.Item else "Treat"
						quest.Progress = task_prog
						table.insert(priority, quest)
					elseif quest_type == "Items" then
						quest.Item = task_info.Item
						quest.Progress = task_prog
						table.insert(priority, quest)
					elseif
						quest_type == "Craft"
						or quest_type == "Share"
						or quest_type == "RJ"
						or quest_type == "Donate"
						or quest_type == "Level"
					then
						if quest_type == "Donate" then
							quest.Item = task_info.Item
						elseif quest_type == "Level" then
							quest.Level = task_info.Level
						end
						quest.Progress = task_prog
						table.insert(priority, quest)
					elseif quest_type == "Puffshrooms" then
						quest.Field = task_info.Zone
						table.insert(puffshrooms, quest)
					elseif quest_type == "Ant" or quest_type == "Rage" or quest_type == "Match" or quest_type == "Rune" then
						table.insert(priority, quest)
					elseif quest_type == "Anomaly" then
						const anomaly = ANOMALY_TAGS[task_info.Tag[2]]
						if anomaly then
							quest.Anomaly = anomaly
							StateQuests.Anomalies[anomaly] = true
							table.insert(priority, quest)
						end
					elseif quest_type == "Mob" then
						quest.MonsterType = task_info.MonsterType
						table.insert(priority, quest)
					elseif quest_type == "Toy" then
						quest.Toy = task_info.Toy
						table.insert(priority, quest)
					elseif quest_type == "Planter Tokens" then
						const field, count = string.gsub(task_info.Tag, "Planter In ", "")
						if FieldNames[field] then
							quest.Field = field
						elseif count == 0 then
							quest.Planter = task_info.Tag
						end

						if quest.Field or quest.Planter then
							table.insert(planters, quest)
						end
					elseif quest_type == "Planter Items" then
						quest.Item = task_info.Item
						table.insert(planters, quest)
					elseif quest_type == "Planter Nectar" then
						quest.NectarType = task_info.NectarType
						quest.Progress = task_prog
						table.insert(planters, quest)
					end
				end
			end
		end
	end

	last_refresh = os.clock()
	table.sort(list, compare)

	if StateConfig.quest_bear_priority then
		const order: { [QuestData]: number } = {}
		for i, quest in priority do
			order[quest] = i
		end

		table.sort(priority, function(a, b)
			const bear_a, bear_b = GetBearPriority(a.NPC), GetBearPriority(b.NPC)
			if bear_a ~= bear_b then
				return bear_a > bear_b
			end
			return order[a] < order[b]
		end)
	end

	--nectar last
	table.sort(planters, function(a, b)
		return a.Type ~= "Planter Nectar" and b.Type == "Planter Nectar"
	end)
end

const function Reset()
	last_refresh = 0
	StateQuests.Current = nil
	StateQuests.Lobs = false
	table.clear(StateQuests.Anomalies)
	table.clear(StateQuests.Tasks)
end

return {
	State = StateQuests,
	GetBearPriority = GetBearPriority,
	IsEnabled = IsEnabled,
	Refresh = Refresh,
	Reset = Reset,
}
