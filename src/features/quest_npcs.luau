const Types = require("@s/types")
const State = require("@s/state")
const Context = State.Context
const StateConfig = require("@s/core/config").State

const Services = require("@s/services")
const Player = Services.LocalPlayer
const ReplicatedStorage = Services.ReplicatedStorage
const WaitWhile = Services.WaitWhile

const Remotes = require("@s/remotes")
const SecureCall = Remotes.SecureCall
const CheckReqs = Remotes.StatTools.CheckReqs

const Movement = require("@s/movement")
const GetPath = require("@s/movement/pathfinding").GetPath

const IsPicked = require("@s/features/xmas_quests").IsPicked
const DialogFeature = require("@s/features/dialog")
const DoDialog = DialogFeature.Run
const Dialog = DialogFeature.Gui

export type NpcJob = {
	Name: string,
	Npc: Instance,
	Position: Vector3,
	Action: "Present" | "Start" | "Finish",
	Title: string,
	Key: string,
}

type QuestPhase = "Start" | "Finish" | "Ongoing" | "Done" | "Locked"

const PRESENT_TAG = "GivePresent"
const MAX_FAILS = 3

--these need custom paths or have dialog options which do more than talking
const SKIPPED = { "Gummy Bear", "Robo Bear", "Stick Bug", "Wind Shrine", "Info" }

const NPC_REQS: { [string]: { Bees: number?, Gate: string? }? } = {
	["Panda Bear"] = { Bees = 5 },
	["Science Bear"] = { Bees = 10 },
	["Dapper Bear"] = { Bees = 10, Gate = "Dapper Shop" },
	["Polar Bear"] = { Bees = 15 },
	["Honey Bee"] = { Bees = 15 },
	["Riley Bee"] = { Bees = 15, Gate = "Red HQ" },
	["Bucko Bee"] = { Gate = "Blue HQ" },
	Onett = { Bees = 30 },
	["Spirit Bear"] = { Bees = 35 },
}

const cooldowns: { [string]: number? } = {}
const fails: { [string]: number? } = {}
const notified: { [string]: boolean? } = {}

const function is_skipped(name: string): boolean
	for _, v in SKIPPED do
		if string.find(name, v, 1, true) then
			return true
		end
	end
	return false
end

const function is_selected(name: string): boolean
	for npc in StateConfig.quest_claim do
		--event npcs have the year in their name, like Bee Bear 2026
		if string.find(name, npc, 1, true) then
			return true
		end
	end
	return false
end

const function is_wanted(name: string, quest: Types.Quest?): boolean
	if quest and not IsPicked(quest) then
		return false
	end
	return quest ~= nil and quest.Theme == "Xmas" and StateConfig.quest_xmas_all or is_selected(name)
end

const function is_unlocked(name: string, data: Types.ClientStatCache): boolean
	const reqs = NPC_REQS[name]
	if not reqs then
		return true
	elseif reqs.Bees and State.Bees < reqs.Bees then
		return false
	end
	return not reqs.Gate or Remotes.IsGateOpen(reqs.Gate, data)
end

--- True if any npc could have something to do
const function IsEnabled(): boolean
	return StateConfig.quest_xmas_all
		or next(StateConfig.quest_claim) ~= nil
		or StateConfig.quest_enabled and StateConfig.quest_xmas and StateConfig.quest_presents
end

const function get_title(quest: Types.Quest, data: Types.ClientStatCache): string
	const display = quest.DisplayName
	if type(display) == "function" then
		const title = SecureCall(display, ReplicatedStorage.Gui.QuestMenu.QuestMenuData, data)
		return if type(title) == "string" then title else quest.Name
	end
	return display or quest.Name
end

--- True if claiming the quest permanently takes something from the player (stickers)
const function takes_items(quest: Types.Quest, data: Types.ClientStatCache): boolean
	local tasks: any = quest.Tasks
	if type(tasks) == "function" then
		tasks = SecureCall(tasks, ReplicatedStorage.Quests, data)
	end

	--can't tell what it takes so leave it to the player
	if type(tasks) ~= "table" then
		return true
	end

	for _, v in tasks do
		if v.Type == "Obtain To Give" then
			return true
		end
	end
	return false
end

const function get_phase(name: string, data: Types.ClientStatCache): QuestPhase
	const quest = Remotes.QuestData[name]
	if not quest or quest.Hidden then
		return "Locked"
	end

	for _, active in data.Quests.Active do
		if active.Name == name then
			for _, progress in Remotes.QuestProgress(quest.Tasks, data, active.StartValues, name) do
				if progress[1] < 1 then
					return "Ongoing"
				end
			end
			return "Finish"
		end
	end

	if not quest.Repeatable and table.find(data.Quests.Completed, name) then
		return "Done"
	end

	return if CheckReqs(data, quest.Requirements :: any) then "Start" else "Locked"
end

const function get_active_from_pool(pool: string, data: Types.ClientStatCache): Types.Quest?
	for _, active in data.Quests.Active do
		const quest = Remotes.QuestData[active.Name]
		if quest and quest.Pool == pool then
			return quest
		end
	end
	return nil
end

const function can_give_present(npc_data: any, data: Types.ClientStatCache): boolean
	for _, event in npc_data.OverrideEvents do
		if
			event.Type ~= "Options"
			or event.StartReqs and not CheckReqs(data, event.StartReqs)
			or event.FinishReqs and CheckReqs(data, event.FinishReqs)
		then
			continue
		end

		for _, option in event.Options do
			const tag = option.ActionTag
			if
				type(tag) == "string"
				and string.sub(tag, 1, #PRESENT_TAG) == PRESENT_TAG
				and (not option.Requirements or CheckReqs(data, option.Requirements))
			then
				return true
			end
		end
	end
	return false
end

--- True if talking to the npc opens a finished quest which takes stickers before anything else
const function WouldTakeStickers(name: string, data: Types.ClientStatCache): boolean
	const npc_data: any = Remotes.NPCData[name]
	if not npc_data then
		return false
	end

	const names: { string } = {}
	for _, event in npc_data.Events do
		if event.Type == "Single Quest" then
			table.insert(names, event.Quest)
		end
	end

	for _, event in npc_data.OverrideEvents do
		if
			event.Type == "Single Quest"
			and not (event.StartReqs and not CheckReqs(data, event.StartReqs))
			and not (event.FinishReqs and CheckReqs(data, event.FinishReqs))
		then
			table.insert(names, event.Quest)
		end
	end

	for _, quest_name in names do
		if get_phase(quest_name, data) == "Finish" and takes_items(Remotes.QuestData[quest_name], data) then
			return true
		end
	end
	return false
end

const function notify_manual(name: string, quest: Types.Quest, data: Types.ClientStatCache)
	if notified[quest.Name] then
		return
	end
	notified[quest.Name] = true

	const notify = assert(State.Notify)
	notify(
		`{get_title(quest, data)} is ready`,
		`{name} takes your stickers for this quest, so talk to them yourself.`,
		{ Persistent = true }
	)
end

--- Finds what talking to the npc would do. Follows the same order as the game's dialog
const function get_job(npc: Instance, data: Types.ClientStatCache): NpcJob?
	const value = npc:FindFirstChild("NPC")
	const platform = npc:FindFirstChild("Platform")
	const available = npc:FindFirstChild("Available")

	if
		not value
		or not value:IsA("StringValue")
		or not platform
		or not platform:IsA("BasePart")
		or available and available:IsA("BoolValue") and not available.Value
	then
		return nil
	end

	const name = value.Value
	const npc_data: any = Remotes.NPCData[name]

	if not npc_data or is_skipped(name) or os.clock() < (cooldowns[name] or 0) then
		return nil
	end

	if not is_unlocked(name, data) or npc_data.TalkReqs and not CheckReqs(data, npc_data.TalkReqs) then
		return nil
	end

	const function job(action: "Present" | "Start" | "Finish", title: string, key: string): NpcJob
		return {
			Name = name,
			Npc = npc,
			Position = platform.Position,
			Action = action,
			Title = title,
			Key = `{action}:{key}`,
		}
	end

	const index, phase = Remotes.GetNextEventPhase(name, data)
	const event = if index then npc_data.Events[index] else nil

	local quest: Types.Quest?
	local key = ""

	if event and event.Type == "Single Quest" then
		key = event.Quest
		quest = Remotes.QuestData[key]
	elseif event and event.Type == "Repeat Quest" then
		key = event.QuestPool
		quest = get_active_from_pool(key, data)
	end

	if phase == "Finish" and quest then
		--the game would claim this first no matter what we came for
		if takes_items(quest, data) then
			if is_wanted(name, quest) then
				notify_manual(name, quest, data)
			end
			return nil
		elseif is_wanted(name, quest) then
			return job("Finish", get_title(quest, data), key)
		end
	end

	if
		StateConfig.quest_presents
		and (StateConfig.quest_xmas or StateConfig.quest_xmas_all)
		and (data.Eggs.Present or 0) > 0
		and can_give_present(npc_data, data)
	then
		return job("Present", "Give Present", name)
	end

	for _, override in npc_data.OverrideEvents do
		if
			override.Type ~= "Single Quest"
			or override.StartReqs and not CheckReqs(data, override.StartReqs)
			or override.FinishReqs and CheckReqs(data, override.FinishReqs)
		then
			continue
		end

		const override_quest = Remotes.QuestData[override.Quest]
		const override_phase = get_phase(override.Quest, data)

		if not override_quest or override_phase ~= "Start" and override_phase ~= "Finish" then
			continue
		end

		if override_phase == "Finish" and takes_items(override_quest, data) then
			if is_wanted(name, override_quest) then
				notify_manual(name, override_quest, data)
			end
			--talking for any other reason would open the sticker prompt
			return nil
		end

		if is_wanted(name, override_quest) then
			return job(override_phase, get_title(override_quest, data), override.Quest)
		end
	end

	if phase == "Start" and key ~= "" and is_wanted(name, quest) then
		return job("Start", if quest then get_title(quest, data) else `{key} Quest`, key)
	end

	return nil
end

const function FindJob(data: Types.ClientStatCache): NpcJob?
	const pos = State.Root.Position
	local best: NpcJob?
	local best_distance = math.huge

	for _, npc in workspace.NPCs:GetChildren() do
		const job = get_job(npc, data)
		if job then
			const distance = (job.Position - pos).Magnitude
			if distance < best_distance then
				best = job
				best_distance = distance
			end
		end
	end

	return best
end

const function failed(name: string)
	const count = (fails[name] or 0) + 1
	fails[name] = count

	if count >= MAX_FAILS then
		fails[name] = nil
		cooldowns[name] = os.clock() + 120
	end
end

--- Returns false if it was cancelled or couldn't get to the npc. Retries are already handled
const function Talk(job: NpcJob): boolean
	const console = assert(State.Console)
	const name = job.Name

	if not Movement.GummyLeave() then
		return false
	end

	local path: Types.Path?
	if (State.Root.Position - job.Position).Magnitude > 9 then
		path = GetPath(State.Root.Position, job.Position, StateConfig.cannon, StateConfig.jump_shortcuts)

		--pathfinding without a route would reset the character
		if not path then
			console.Warn("No path to", name)
			cooldowns[name] = os.clock() + 300
			return true
		end
	end

	console.Status(true, "Talking to", name, `({job.Title})`)

	if not Movement.Move(job.Position, name, path, true) then
		if not Context.Cancelled then
			failed(name)
		end
		return false
	end

	Remotes.Button("NPCs", nil, Player, job.Npc)

	const opened = WaitWhile(function()
		return not Context.Cancelled and not Dialog.Visible
	end, 4)

	if Context.Cancelled then
		return false
	end

	if not opened then
		failed(name)
		return false
	end

	const ok = DoDialog(if job.Action == "Present" then "Give Present" else nil)
	if Context.Cancelled then
		return false
	end

	if not ok then
		failed(name)
		return false
	end

	--wait for the server to update the quest
	const changed = WaitWhile(function()
		const new = get_job(job.Npc, Remotes.Cache())
		return not Context.Cancelled and new ~= nil and new.Key == job.Key
	end, 5)

	if changed then
		fails[name] = nil
		console.Log(
			if job.Action == "Finish" then "Claimed" elseif job.Action == "Start" then "Accepted" else "Gave present:",
			if job.Action == "Present" then name else job.Title
		)
	else
		failed(name)
	end

	return not Context.Cancelled
end

return {
	IsEnabled = IsEnabled,
	FindJob = FindJob,
	Talk = Talk,
	WouldTakeStickers = WouldTakeStickers,
}
