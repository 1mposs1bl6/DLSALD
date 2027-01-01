const Types = require("@s/types")
const Manager = require("@s/core/manager")

const Config = require("@s/core/config")
const StateConfig = Config.State

const State = require("@s/state")
const Context = State.Context

const Services = require("@s/services")
const Player = Services.LocalPlayer
const RunService = Services.RunService
const WaitWhile = Services.WaitWhile

const Remotes = require("@s/remotes")
const FormatNum = require("@s/utils/format").FormatNum
const Field = require("@s/movement/field")
const Walk = require("@s/movement/walk")
const CannonGlide = require("@s/movement/cannon_glide")

const Farm = require("@s/tasks").Farm
const CollectLoot = require("@s/features/collect_loot")
const ClampToField = require("@s/features/clamp_to_field")
const GetBagPercentage = require("@s/features/instant_convert").GetBagPercentage
const Materials = require("@s/features/materials").Run
const QuestNpcs = require("@s/features/quest_npcs")
const StickBug = require("@s/features/stickbug")

const DialogFeature = require("@s/features/dialog")
const DoDialog = DialogFeature.Run
const Dialog = DialogFeature.Gui
const ScreenGui = Player.PlayerGui.ScreenGui

const NPC_NAME = "Stick Bug"
const TRANSLATOR = { { Type = "Have Flags", Flags = { "StickBugTranslated" } } }

--he gives his quest and asks for presents before he shows the options
const MAX_TALKS = 4
const MAX_FAILS = 3
const FAIL_COOLDOWN = 600

--bees still reach him from here
const FIGHT_RANGE = 20
const NYMPH_DISTANCE = 8

--while he's hiding, pollen has to be collected right where he is
const HIDING_TIME = 5
const HIDING_RANGE = 12

const LOOT_TIME = 10
const LOOT_WAIT = 2
const END_LOOT_TIME = 20
const END_LOOT_WAIT = 5

--he starts building them at this level
const TOTEM_LEVEL = 6
const TOTEM_INTERVAL = 3
const TOTEM_TIME = 45
const TOTEM_RANGE = 12

--loot is gone if we come back later than this
const LOOT_GONE_TIME = 60

--a full bag can't collect any pollen
const FULL_BAG = 99

local next_try = 0
local fails = 0
local last_notice: string?
local last_problem: string?
local status: string?

--last field where we fought him, until the loot at the end is collected
local fought: string?
local fought_at = 0

const function set_status(text: string)
	if text ~= status then
		status = text
		const console = assert(State.Console)
		console.Status(true, text)
	end
end

--- Says why he can't be started, only once until something changes
const function wait_for(message: string, duration: number): boolean
	if last_notice ~= message then
		last_notice = message
		const console = assert(State.Console)
		console.Warn("Stick Bug Challenge:", message)
	end

	next_try = os.clock() + duration
	return true
end

const function failed(message: string): boolean
	fails += 1
	if fails >= MAX_FAILS then
		fails = 0
		return wait_for(`{message}, trying again in {FAIL_COOLDOWN / 60} minutes`, FAIL_COOLDOWN)
	end

	next_try = os.clock() + 2
	return false
end

--- Tickets have a second window which asks if we're sure.
--- The dialog waits until it's answered, so it always needs an answer
const function answer_question()
	const box: any = ScreenGui:FindFirstChild("QuestionBox")

	while box and Dialog.Visible and RunService.Heartbeat:Wait() do
		if not box.Visible then
			continue
		end

		--it ignores clicks at first
		task.wait(0.4)

		const accept = not Context.Cancelled and string.find(box.Box.TextBox.Text, "50", 1, true) ~= nil
		const button = if accept then box.Box.YesButton else box.Box.NoButton

		for _, connection in getconnections(button.MouseButton1Click) do
			const fn = connection.Function
			if fn then
				Remotes.SecureCall(fn, Services.ReplicatedStorage.Gui.QuestionBox)
			end
		end

		WaitWhile(function()
			return box.Visible
		end, 1)
	end
end

--- Says what went wrong in the dialog, only once until something changes
const function report_dialog()
	const info = DialogFeature.Last
	const problem = if info.Error
		then `clicking failed: {info.Error}`
		elseif info.Answers then `couldn't pick the entry, his answers were: {info.Answers}`
		else nil

	if problem and problem ~= last_problem then
		last_problem = problem
		const console = assert(State.Console)
		console.Warn("Stick Bug Challenge:", problem)
	end
end

--- Returns true if the challenge started
const function talk(npc: Instance, entry: Types.StickBugEntry): boolean
	Remotes.Button("NPCs", nil, Player, npc)

	const opened = WaitWhile(function()
		return not Context.Cancelled and not Dialog.Visible
	end, 4)

	if not opened or Context.Cancelled then
		return false
	end

	if entry == "Paid" then
		task.spawn(answer_question)
	end

	const _, picked = DoDialog(StickBug.OPTIONS[entry])
	if Context.Cancelled then
		return false
	elseif not picked then
		report_dialog()
		return false
	end

	return WaitWhile(function()
		return not Context.Cancelled and not StickBug.IsActive()
	end, 15) and not Context.Cancelled
end

--- Pathfinding has no route from up there and would reset the character
const function get_down(platform: Vector3)
	if not CannonGlide.IsThere(platform) then
		return
	end

	const name = StickBug.Challenge.Field or "Sunflower Field"
	const zone: any = workspace.FlowerZones:FindFirstChild(name)
	const goal = if zone then zone.Position else Vector3.zero
	const direction = Vector3.new(goal.X - platform.X, 0, goal.Z - platform.Z).Unit

	if Walk.MoveTowardFor(State.Humanoid, State.Root, platform + direction * 60, 4) then
		Walk.WaitUntilLanded(State.Character, State.Humanoid)
	end
end

const function start(entry: Types.StickBugEntry, data: Types.ClientStatCache): boolean
	const npc = workspace.NPCs:FindFirstChild(NPC_NAME)
	const part = if npc then npc:FindFirstChild("Platform") else nil

	if not npc or not part or not part:IsA("BasePart") then
		return wait_for("Stick Bug isn't in this server", FAIL_COOLDOWN)
	elseif not Remotes.StatTools.CheckReqs(data, TRANSLATOR :: any) then
		return wait_for("give him a Translator first", FAIL_COOLDOWN)
	elseif QuestNpcs.WouldTakeStickers(NPC_NAME, data) then
		return wait_for("he would take stickers for your quest first, so talk to him yourself", 60)
	end

	const platform = part.Position
	set_status("Going up to Stick Bug")

	if not CannonGlide.IsThere(platform) then
		const ok, message = CannonGlide.Go(platform)
		if Context.Cancelled or State.Humanoid.Health <= 0 then
			return false
		elseif not ok then
			return failed(message or "couldn't get up to him")
		end
	end

	const console = assert(State.Console)
	set_status("Talking to Stick Bug")

	const challenge = StickBug.Challenge
	local started = false
	challenge.Own = true

	for _ = 1, MAX_TALKS do
		--someone else can start it while we're on the way
		started = StickBug.IsActive()
		if started then
			challenge.Own = false
			console.Log("Someone else already started the Stick Bug Challenge")
			break
		end

		started = talk(npc, entry)
		if started then
			if entry == "Paid" then
				StickBug.AddPaid()
			end
			console.Log("Started the Stick Bug Challenge", if entry == "Paid" then "for 50 Tickets" else "with the free entry")
			break
		elseif Context.Cancelled or State.Humanoid.Health <= 0 then
			break
		end
	end

	if not started then
		challenge.Own = false
	end

	if Context.Cancelled or State.Humanoid.Health <= 0 then
		return false
	end
	get_down(platform)

	if started then
		fails = 0
		last_notice = nil
		last_problem = nil
		return false
	end
	return failed("couldn't start it at Stick Bug")
end

const function create_options(): Types.Context
	return {
		SkipMask = true,
		SkipMats = true,
		SkipSprinklers = true,
		SkipAvoidMobs = true,
		SkipStatus = true,
		SkipConvert = not StateConfig.stickbug_convert or GetBagPercentage() < FULL_BAG,
	}
end

const function use_materials()
	const stingers = StateConfig.stingers and StateConfig.stingers_wl[NPC_NAME]
	const star_saw = StateConfig.starsaw and StateConfig.starsaw_wl[NPC_NAME]

	if stingers or star_saw then
		Materials(nil, { Skip = true, Stingers = stingers, StarSaw = star_saw })
	end
end

const function destroy_totem(totem: Types.StickBugTotem)
	set_status(`Destroying a Defense Totem in {totem.Field}`)
	Field.Set(totem.Field, true)
	const end_time = os.clock() + TOTEM_TIME

	while totem.Instance.Parent and StickBug.IsActive() and RunService.Heartbeat:Wait() do
		if Context.Cancelled or State.Humanoid.Health <= 0 then
			return
		elseif os.clock() > end_time then
			StickBug.IgnoreTotem(totem.Instance)
			return
		end

		const options = create_options()
		options.Origin = ClampToField(totem.Pos)
		options.Range = TOTEM_RANGE
		Farm(options)
	end

	if StateConfig.stickbug_loot then
		CollectLoot(totem.Field, LOOT_TIME, LOOT_WAIT, true)
	end
end

const function finish(field: string)
	const console = assert(State.Console)
	const challenge = StickBug.Challenge
	fought = nil

	console.Log(`Stick Bug Challenge ended at lvl {challenge.Level}, score: {FormatNum(challenge.Score)}`)
	challenge.Own = false

	if os.clock() - fought_at < LOOT_GONE_TIME then
		set_status("Collecting loot from Stick Bug")
		Field.Set(field, true)
		CollectLoot(field, END_LOOT_TIME, END_LOOT_WAIT, true)
	end

	const window: any = ScreenGui:FindFirstChild("RewardsPopUp")
	if window and window.Visible and string.find(window.AmuletFrame.Title.Text, NPC_NAME, 1, true) then
		const notify = assert(State.Notify)
		notify("New Stick Bug Amulet", "Choose which one to keep, Atlas doesn't do it for you.", { Persistent = true })
	end
end

const function fight()
	local field: string?
	local level: number?
	local watched: Instance?
	local last_health = math.huge
	local last_damage = os.clock()
	local next_totem = 0

	while RunService.Heartbeat:Wait() and not Context.Cancelled and State.Humanoid.Health > 0 do
		const now = os.clock()
		const target = StickBug.Find()

		if not target then
			break
		end
		fought = target.Field
		fought_at = now

		--he drops a ring of items before he goes to the next field
		if field and level and target.Level > level and StateConfig.stickbug_loot then
			level = target.Level
			set_status(`Collecting loot in {field}`)
			CollectLoot(field, LOOT_TIME, LOOT_WAIT, true)
			continue
		end
		level = target.Level

		if StateConfig.stickbug_totems and target.Level >= TOTEM_LEVEL and now >= next_totem then
			next_totem = now + TOTEM_INTERVAL
			const totem = StickBug.FindTotem()

			if totem then
				destroy_totem(totem)
				field = nil
				continue
			end
		end

		if target.Field ~= field then
			field = target.Field
			Field.Set(target.Field, true)
		end

		const root, health = target.Root, target.Health
		const arrived = Field.Find(State.Root.Position) == field

		if not arrived or target.Model ~= watched or not health or health < last_health then
			last_damage = now
		end
		watched = target.Model
		last_health = health or math.huge

		--his attacks can throw us out, there's no path from the air
		if not arrived and not Walk.WaitUntilLanded(State.Character, State.Humanoid) then
			continue
		end

		--bees can't attack him while he's hiding, so his health stops going down
		const hiding = root ~= nil and now - last_damage > HIDING_TIME
		const distance = if hiding then 0 else StateConfig.stickbug_distance

		const options = create_options()
		options.Avoid = StickBug.GetAvoid(root, distance, NYMPH_DISTANCE)

		if root then
			options.Origin = ClampToField(root.Position)
			options.Range = if hiding then HIDING_RANGE else distance + FIGHT_RANGE
		end

		if not root then
			set_status(`Waiting for Stick Bug in {field}`)
		elseif hiding then
			set_status(`Collecting pollen where Stick Bug is hiding in {field}`)
		else
			set_status(`Fighting lvl {target.Level} Stick Bug in {field}`)
			use_materials()
		end
		Farm(options)
	end
end

Manager.Add("stickbug", function()
	status = nil

	if StickBug.Find() then
		fight()
		return false
	elseif fought and not StickBug.IsActive() then
		finish(fought)
		return false
	elseif StickBug.IsActive() or os.clock() < next_try then
		return true
	end

	const data = Remotes.Cache()
	const entry = StickBug.GetEntry(data)
	return if entry then start(entry, data) else true
end)

const Toggle = require("@s/listeners/events/stickbug")
Toggle()

Config.OnChange("stickbug", function()
	Toggle()

	next_try = 0
	fails = 0
	last_notice = nil
	last_problem = nil

	const t1 = State.Task1
	if not StateConfig.stickbug and t1 and t1.Name == "stickbug" then
		Context.Cancelled = true
	end
end)

--start right away instead of waiting for the cooldown
for _, name in { "stickbug_free", "stickbug_tickets" } do
	Config.OnChange(name, function()
		next_try = 0
	end)
end

Config.OnChange("stickbug_join", StickBug.Refresh)
return nil
