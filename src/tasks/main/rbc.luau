-- Based on the Robo Bear Challenge task by amer6767 in Chris12089/atlasbss#46 (AGPL-3.0-only)
const Types = require("@s/types")
const Manager = require("@s/core/manager")
const Config = require("@s/core/config")
const StateConfig = Config.State

const State = require("@s/state")
const Context = State.Context

const Services = require("@s/services")
const Player = Services.LocalPlayer
const WaitWhile = Services.WaitWhile

const Remotes = require("@s/remotes")
const Event = Remotes.Event

const Field = require("@s/movement/field")
const Movement = require("@s/movement")
const GetPath = require("@s/movement/pathfinding").GetPath

const Equip = require("@s/features/equipment").Equip
const QuestTool = require("@s/features/quest_tool")
const Materials = require("@s/features/materials")
const QuestNpcs = require("@s/features/quest_npcs")

const Amulets = require("@s/features/amulets")
const Cogmowers = require("@s/features/cogmowers")
const Mondo = require("@s/features/mondo")
const Precise = require("@s/features/precise")
const Boosters = require("@s/features/boosters")
const Drives = require("@s/features/drives")
const FormatNum = require("@s/utils/format").FormatNum
const DriveShop = require("@s/movement/shops").DigitalBeeShop
const RBC = require("@s/features/rbc")
const StateRBC = RBC.State

const Talk = require("@s/features/npc_talk")
const LastDialog = require("@s/features/dialog").Last

const ROBO_BEAR = "Robo Bear"

--the same delay the game has before its buttons work
const CHOICE_DELAY = 0.6
const CHOICE_RETRY = 4

--how long the next window can take after an option was picked
const WINDOW_TIMEOUT = 15

const MAX_FAILS = 4
const FAIL_COOLDOWN = 120

const MAX_DRIVES = 10
const DRIVE_COOLDOWN = 60

local next_talk = 0
local fails = 0
local last_pass: number?
local next_drive = 0

--the step which was already answered, by its PhaseTime
local answered: number?
local answered_at = 0

local last_notice: string?
local last_problem: string?

--- Says why it's waiting, only once until something changes
const function notice(message: string)
	if last_notice ~= message then
		last_notice = message
		const console = assert(State.Console)
		console.Warn("Robo Bear Challenge:", message)
	end
end

const function wait_and_farm(message: string, duration: number): boolean
	notice(message)
	next_talk = os.clock() + duration
	return true
end

const function failed(): boolean
	fails += 1
	next_talk = os.clock() + 2

	if fails >= MAX_FAILS then
		fails = 0
		return wait_and_farm("Couldn't talk to Robo Bear, trying again in 2 minutes", FAIL_COOLDOWN)
	end
	return false
end

--- Says why the option couldn't be picked, only once until something changes
const function report_dialog()
	const problem = if LastDialog.Error
		then `clicking failed: {LastDialog.Error}`
		elseif LastDialog.Answers then `couldn't pick the option, their answers were: {LastDialog.Answers}`
		else nil

	if problem and problem ~= last_problem then
		last_problem = problem
		const console = assert(State.Console)
		console.Warn("Robo Bear Challenge:", problem)
	end
end

--- Returns false if it was cancelled or failed
const function go_to(pos: Vector3, name: string): boolean
	if not Movement.GummyLeave() then
		return false
	end

	local path: Types.Path?
	if (State.Root.Position - pos).Magnitude > 9 then
		path = GetPath(State.Root.Position, pos, StateConfig.cannon, StateConfig.jump_shortcuts)

		--pathfinding without a route would reset the character
		if not path then
			return false
		end
	end
	return Movement.Move(pos, name, path, true)
end

--- `option`: text of the option which starts the challenge or the next round
const function talk(option: string, data: Types.ClientStatCache): boolean
	const npc = workspace.NPCs:FindFirstChild(ROBO_BEAR)
	const platform = if npc then npc:FindFirstChild("Platform") else nil

	if not npc or not platform or not platform:IsA("BasePart") then
		return wait_and_farm("Robo Bear isn't in this server", FAIL_COOLDOWN)
	end

	if QuestNpcs.WouldTakeStickers(ROBO_BEAR, data) then
		return wait_and_farm("Robo Bear would take a sticker for your quest first, so talk to them yourself", 30)
	end

	const console = assert(State.Console)
	console.Status(true, "Talking to Robo Bear")

	if not go_to(platform.Position, ROBO_BEAR) then
		return if Context.Cancelled then false else failed()
	end

	--during Beesmas they first give their quest, or open with other text and an option for presents
	--so only the option matters, not what they say
	const result = Talk(npc, option)
	if Context.Cancelled then
		return false
	elseif not result.Picked then
		report_dialog()
		return failed()
	end

	WaitWhile(function()
		return not Context.Cancelled and not StateRBC.Phase
	end, WINDOW_TIMEOUT)

	--the window freezes the player, so this is also cancelled when it worked
	if StateRBC.Phase then
		fails = 0
		last_notice = nil
		last_problem = nil
		console.Log(if option == RBC.OPTIONS.Start then "Started Robo Bear's Challenge" else "Started the next round")
		return false
	end
	return if Context.Cancelled then false else failed()
end

--- Returns true if a pass was bought
const function buy_pass(data: Types.ClientStatCache): boolean
	const now = os.clock()
	if not StateConfig.rbc_buy_pass or last_pass and now - last_pass < StateConfig.rbc_pass_cooldown * 60 then
		return false
	end

	const toy = workspace.Toys:FindFirstChild("Robo Pass Dispenser")
	const platform = if toy then toy:FindFirstChild("Platform") else nil
	const cost = if toy then toy:FindFirstChild("CostAmount") else nil

	if
		not toy
		or not platform
		or not platform:IsA("BasePart")
		or not cost
		or not cost:IsA("IntValue")
		or (data.Eggs.Ticket or 0) < cost.Value
		or not go_to(platform.Position, toy.Name)
	then
		return false
	end

	const text, color = Remotes.Button("Toys", true, Player, toy)
	if not text or color == "Red" then
		return false
	end

	Remotes.Button("Toys", nil, Player, toy)
	last_pass = now

	return WaitWhile(function()
		return not Context.Cancelled and (Remotes.Cache().Eggs.RoboPass or 0) <= 0
	end, 5) and not Context.Cancelled
end

--- Spends Cogs on the selected drives between two rounds. Returns false if something else has to be done first
const function buy_drives(round: number, data: Types.ClientStatCache): boolean
	if
		round < StateConfig.rbc_drives_round
		or os.clock() < next_drive
		or not next(StateConfig.rbc_buy_drives)
		or not Drives.GetNext(data)
	then
		return true
	end

	next_drive = os.clock() + DRIVE_COOLDOWN
	const console = assert(State.Console)
	console.Status(true, "Buying drives")

	if not go_to(DriveShop, "Robo Bear's Shop") then
		return false
	end

	for _ = 1, MAX_DRIVES do
		const drive = if Context.Cancelled then nil else Drives.GetNext(Remotes.Cache())
		if not drive then
			break
		end

		console.Status(true, `Buying a {drive.Name} Drive for {FormatNum(drive.Honey)} honey`)
		if not Drives.Buy(drive) then
			console.Warn(`Couldn't buy a {drive.Name} Drive`)
			break
		end
		task.wait(0.5)
	end
	return not Context.Cancelled
end

--- Runs the sticker stacker as a part of the challenge. Returns true if there was nothing to do
const function use_stacker(context: Types.Context): boolean
	for _, entry in Manager.Queue do
		if entry.Name == "stacker" then
			return entry.FN(context, true) ~= false
		end
	end
	return true
end

--- Equips the mask and tool for the next round
const function equip(round: number)
	const color = string.lower(StateConfig.rbc_preset)
	const items = {
		if StateConfig.rbc_mask and round >= StateConfig.rbc_mask_min_round then Config.Values[`rbc_{color}_mask`] else nil,
		if StateConfig.rbc_tool and round >= StateConfig.rbc_tool_min_round then Config.Values[`rbc_{color}_tool`] else nil,
	}

	for _, item in items do
		if type(item) == "string" and not State.Character:FindFirstChild(item) then
			Equip(item)
		end
	end
end

const function choose(phase: Types.RBCPhase, data: Types.ClientStatCache)
	const now = os.clock()
	const shown_at = StateRBC.PhaseTime

	if now - shown_at < CHOICE_DELAY or answered == shown_at and now - answered_at < CHOICE_RETRY then
		return
	end
	answered = shown_at
	answered_at = now

	if phase == "End" then
		Event.RoboBearClaimRewards()
		Remotes.CloseRBCPrompt()
		RBC.SetPhase(nil)
		--the new amulet needs a moment to arrive
		next_talk = now + 8

		const console = assert(State.Console)
		console.Log("Finished Robo Bear's Challenge")
		return
	end

	const challenge = RBC.GetChallenge(data)
	if not challenge then
		return
	end
	const options = StateRBC.Options

	if phase == "Quest" then
		if RBC.ShouldRerollQuest(options, challenge.Round) then
			Event.RoboBearReroll()
			return
		end

		const quest = RBC.ChooseQuest(options, challenge.Round)
		if quest then
			Event.RoboBearQuestSelect(quest)
		end
	elseif phase == "Bee" then
		const bee, reroll = RBC.ChooseBee(options, data, challenge)
		if reroll then
			StateRBC.BeeRerolls += 1
			Event.RoboBearReroll()
		elseif bee then
			Event.RoboBearBeeSelect(bee)
		end
	else
		const upgrade = RBC.ChooseUpgrade(options, data, challenge)
		if upgrade then
			StateRBC.Bought[options[upgrade][1]] = true
			Event.RoboBearUpgradeSelect(upgrade)
		elseif RBC.ShouldRerollUpgrades(data, challenge) then
			StateRBC.UpgradeRerolls += 1
			Event.RoboBearReroll()
		else
			Event.RoboBearRoundStart()
		end
	end
end

const function play_round(
	context: Types.Context,
	challenge: Types.RBCChallenge,
	data: Types.ClientStatCache
): boolean | string
	const quest = challenge.ActiveQuest
	const progress = if quest then Remotes.QuestProgress(quest.Tasks, data) else {}
	const now = os.clock()

	const quit = StateConfig.rbc_quit_at_round and challenge.Round >= StateConfig.rbc_disable_at_round_min
	const done = quit or RBC.IsComplete(quest, progress)
	if done then
		if now - answered_at >= CHOICE_RETRY then
			answered_at = now
			--true ends the whole challenge, like the quit button
			Event.RoboBearRoundEnd(quit)
		end
	end

	--a round with Cogmowers can only be finished by killing them, so they go before farming
	if not done and Cogmowers.Hunt(challenge, progress) then
		return false
	end

	const round = challenge.Round
	Precise.Status.Maintain = StateConfig.rbc_precise and round >= StateConfig.rbc_precise_min

	if not done then
		if StateConfig.rbc_boosters and round >= StateConfig.rbc_boosters_round and Boosters.UseToys() ~= nil then
			return false
		elseif StateConfig.rbc_stacker and round >= StateConfig.rbc_stacker_round and not use_stacker(context) then
			return false
		end
	end

	const field = RBC.GetField(quest, progress)
	if field ~= State.FieldName then
		Field.Set(field, true)
	end

	const in_field = Field.Find(State.Root.Position) == field
	if in_field then
		Materials.RunRBC(round, data)

		if StateConfig.rbc_boosters and round >= StateConfig.rbc_boosters_round and not done then
			Boosters.UseItems(StateConfig.boosters_wanted, field)
		end
	end

	if quest and StateConfig.rbc_goo_method == "Gumdrops" and in_field then
		for i, v in quest.Tasks do
			if v.Type == "Collect Goo" and progress[i] and progress[i][1] < 1 then
				Materials.Run(context, { Skip = true, Gumdrops = true })
				break
			end
		end
	end

	const console = assert(State.Console)
	console.Status(true, `RBC round {round} in {field}`)
	return "farm"
end

Manager.Add("rbc", function(context)
	const data = Remotes.Cache()
	const challenge = RBC.GetChallenge(data)
	const phase = StateRBC.Phase
	const frozen = Remotes.IsPlayerFrozen()

	--the round where the player takes over
	const stop_at = StateConfig.rbc_disable_at_round_min
	if challenge and StateConfig.rbc_disable_at_round and not StateConfig.rbc_quit_at_round then
		if RBC.GetRound(challenge) >= stop_at and not RBC.IsRunning(challenge) and phase ~= "End" then
			const notify = assert(State.Notify)
			notify("Auto RBC is now off", `You asked to play from round {stop_at} yourself.`, { Persistent = true })
			Config.Set("rbc_enabled", false)
			return true
		end
	end

	if phase then
		--the window freezes the player, so it was closed if they can move
		if frozen or os.clock() - StateRBC.PhaseTime < 3 then
			choose(phase, data)
			return false
		end
		RBC.SetPhase(nil)
	elseif frozen then
		if challenge and not RBC.IsRunning(challenge) then
			notice("The window was open before the script started, so pick this step yourself")
		end
		return true
	end

	if challenge and RBC.IsRunning(challenge) then
		return play_round(context, challenge, data)
	end
	Precise.Status.Maintain = false

	--the menus task already picked the option in their dialog
	if os.clock() - StateRBC.PickedTime < WINDOW_TIMEOUT then
		return false
	end

	if os.clock() < next_talk then
		--stay close to Robo Bear for a quick retry
		return fails == 0
	end

	--a new run could replace the amulet, the amulet task answers this if it can
	if not challenge and Amulets.GetWindow("Cog Amulet") then
		return wait_and_farm("choose a Cog Amulet first, or turn on Auto Keep Old", 5)
	end

	--it leaves before a new run would be over, and can't be hurt during one
	if not challenge and Mondo.GetGoal() then
		return true
	end

	if challenge then
		const round = RBC.GetRound(challenge)
		if not buy_drives(round, data) then
			return false
		end

		equip(round)
		return if Context.Cancelled then false else talk(RBC.OPTIONS.Round, data)
	end

	if not table.find(data.Quests.Completed, "Robo1") then
		return wait_and_farm("Repair Robo Bear first to unlock the challenge", 60)
	elseif (data.Eggs.RoboPass or 0) <= 0 and not buy_pass(data) then
		return if Context.Cancelled then false else wait_and_farm("No Robo Pass, farming until you have one", 15)
	end

	--a quest could have changed it to a weak one
	if not QuestTool.Restore() then
		return false
	end
	return talk(RBC.OPTIONS.Start, data)
end)

const function refresh()
	const enabled = StateConfig.rbc_enabled
	next_talk, next_drive, fails = 0, 0, 0
	last_notice, last_problem = nil, nil
	Precise.Status.Maintain = false

	Manager.Cancel("rbc", enabled, State.Task1, "Cancelled", true)
end

refresh()
Config.OnChange("rbc_enabled", refresh)

return nil
