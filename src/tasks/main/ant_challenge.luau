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
const ScreenGui = Player.PlayerGui.ScreenGui

const Remotes = require("@s/remotes")
const Movement = require("@s/movement")
const Walk = require("@s/movement/walk")
const GetPath = require("@s/movement/pathfinding").GetPath

const Ants = require("@s/features/ants")
const Quests = require("@s/features/quests")
const Toys = require("@s/features/toys")
const Materials = require("@s/features/materials").Run

const NAME = "Ant Challenge"
const MIN_BEES = 20

const FREE_DISPENSER = "Free Ant Pass Dispenser"
const TICKET_DISPENSER = "Ant Pass Dispenser"
const TICKET_COST = 10

--it takes 5 minutes
const MAX_TIME = 330

const CHECK_INTERVAL = 2
const MAX_FAILS = 3
const FAIL_COOLDOWN = 600

--the hive can't keep up with more ants than this, so we stop digging until some are gone
const MAX_ANTS = 15

const PLAN_INTERVAL = 0.05
const SPRINKLER_TIME = 1.2
const SPRINKLER_DISTANCE = 12

const SPRINKLERS: { [string]: number? } = {
	["Silver Soakers"] = 2,
	["Golden Gushers"] = 3,
	["Diamond Drenchers"] = 4,
}

local next_try = 0
local fails = 0
local last_notice: string?

--- Says why it can't be done, only once until something changes
const function wait_for(message: string, duration: number): boolean
	if last_notice ~= message then
		last_notice = message
		const console = assert(State.Console)
		console.Warn(`{NAME}:`, message)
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

--- Quest which needs ants or pollen from their field
const function get_quest(): Types.QuestData?
	if not StateConfig.quest_ants or not Quests.IsEnabled() then
		return nil
	end
	Quests.Refresh()

	for _, quest in Quests.State.Priority do
		if quest.Type == "Ant" then
			return quest
		end
	end
	return nil
end

const function get_passes(): number
	return Remotes.Cache().Eggs.AntPass or 0
end

const function get_toy(name: string): (Instance?, Vector3)
	const toy = workspace.Toys:FindFirstChild(name)
	const platform = if toy then toy:FindFirstChild("Platform") else nil

	if toy and platform and platform:IsA("BasePart") then
		return toy, platform.Position
	end
	return nil, Vector3.zero
end

const function can_use(toy: Instance): boolean
	const text, color = Remotes.Button("Toys", true, Player, toy)
	return text ~= nil and color ~= "Red"
end

--- Walks there. The path is checked first, walking without one would reset the character
const function go_to(name: string, pos: Vector3): boolean
	if not Movement.GummyLeave() then
		return false
	end

	const root = State.Root
	local path: Types.Path?

	if (root.Position - pos).Magnitude > 9 then
		path = GetPath(root.Position, pos, StateConfig.cannon, StateConfig.jump_shortcuts)
		if not path then
			return false
		end
	end
	return Movement.Move(pos, name, path, true)
end

const function get_dispenser(data: Types.ClientStatCache): string?
	const free = get_toy(FREE_DISPENSER)
	if free and Toys.GetCooldown(FREE_DISPENSER, free, data) <= 0 then
		return FREE_DISPENSER
	end

	if StateConfig.ant_buy_pass and (data.Eggs.Ticket or 0) >= TICKET_COST then
		const paid = get_toy(TICKET_DISPENSER)
		if paid and can_use(paid) then
			return TICKET_DISPENSER
		end
	end
	return nil
end

const function get_pass(name: string): boolean
	const toy, pos = get_toy(name)
	const console = assert(State.Console)
	console.Status(true, "Getting an Ant Pass")

	if not toy or not go_to(name, pos) then
		return if Context.Cancelled or State.Humanoid.Health <= 0 then false else failed("couldn't get to the Ant Passes")
	end

	const before = get_passes()
	Remotes.Button("Toys", false, Player, toy)

	WaitWhile(function()
		return not Context.Cancelled and get_passes() <= before
	end, 5)

	if get_passes() > before then
		console.Log("Got an Ant Pass", if name == TICKET_DISPENSER then `for {TICKET_COST} Tickets` else "for free")
		return false
	end
	return if Context.Cancelled then false else failed("couldn't get an Ant Pass")
end

--- The window where you choose an amulet after the challenge
const function get_window(): any
	const window: any = ScreenGui:FindFirstChild("RewardsPopUp")
	if not window or not window.Visible then
		return nil
	end

	const frame = window.AmuletFrame
	return if frame.InfoNew.Text ~= "" and string.find(frame.Title.Text, "Ant Amulet", 1, true) then window else nil
end

--- Returns true if the player still has to choose
const function choose_amulet(): boolean
	const window = get_window()
	if not window then
		return false
	end

	if StateConfig.amulet_ant_old and window.AmuletFrame.InfoOld.Text ~= "None" then
		--it ignores clicks at first
		task.wait(0.7)

		for _, connection in getconnections(window.NoButton.MouseButton1Click) do
			const fn = connection.Function
			if fn then
				Remotes.SecureCall(fn, Services.ReplicatedStorage.Gui.RewardsPopUp)
			end
		end

		WaitWhile(function()
			return window.Visible
		end, 2)

		if not window.Visible then
			const console = assert(State.Console)
			console.Log("Kept the old Ant Amulet")
			return false
		end
	end

	return true
end

const function get_busy(toy: Instance): boolean
	const busy = toy:FindFirstChild("Busy")
	return busy ~= nil and busy:IsA("BoolValue") and busy.Value
end

--- Number on one of the boards in the challenge
const function read_board(toy: Instance, name: string): number?
	const board: any = toy:FindFirstChild(name)
	const gui = if board then board:FindFirstChild("Gui") else nil
	const label = if gui then gui:FindFirstChild("TextLabel") else nil
	return if label then tonumber(string.match((string.gsub(label.Text, ",", "")), "%d+")) else nil
end

const function get_kills(): number
	const totals: any = Remotes.Cache().Totals
	return totals and totals.Kills and totals.Kills["Fire Ant"] or 0
end

const function use_materials()
	const stingers = StateConfig.stingers and StateConfig.stingers_wl[NAME]
	const star_saw = StateConfig.starsaw and StateConfig.starsaw_wl[NAME]

	if stingers or star_saw then
		Materials(nil, { Skip = true, Stingers = stingers, StarSaw = star_saw })
	end
end

const function is_running(): boolean
	return State.Active and StateConfig.autofarm and State.Humanoid.Health > 0
end

--- Places sprinklers while walking around, standing still for it would be too dangerous
const function create_sprinklers(): (Vector3, number) -> ()
	const placed: { Vector3 } = {}
	const equipped = Remotes.Cache().EquippedSprinkler
	const amount = if equipped then SPRINKLERS[equipped] or 1 else 0
	local next_sprinkler = os.clock() + 1

	return function(pos: Vector3, now: number)
		if #placed >= amount or now < next_sprinkler or Walk.InAir(State.Character, State.Humanoid) then
			return
		end

		if not Ants.IsInside(pos, -4) then
			return
		end
		for _, other in placed do
			if (other - pos).Magnitude < SPRINKLER_DISTANCE then
				return
			end
		end

		table.insert(placed, pos)
		next_sprinkler = now + SPRINKLER_TIME
		Remotes.Event.PlayerActivesCommand({ Name = "Sprinkler Builder" })
	end
end

const function play(toy: Instance)
	const console = assert(State.Console)
	const kills = get_kills()
	const started = os.clock()
	const place_sprinkler = create_sprinklers()

	local score, round = 0, 0
	local status: string?
	local direction = Vector3.zero
	local next_plan, next_info = 0, 0
	local outside_since: number?

	Ants.Reset()
	State.SprinklersField = nil

	while is_running() and get_busy(toy) do
		--the default controls stop us every frame before this
		RunService.PreRender:Wait()

		--other tasks would only waste the pass, and every new ant cancels us too
		Context.Cancelled = nil
		Context.Cancelled2 = nil

		const now = os.clock()
		const pos = State.Root.Position

		if Ants.IsInside(pos, 15) then
			outside_since = nil
		else
			const since = outside_since or now
			outside_since = since
			if now - since > 2 then
				break
			end
		end

		if now - started > MAX_TIME then
			break
		end

		if now >= next_plan then
			next_plan = now + PLAN_INTERVAL

			const zones, alive = Ants.Read(toy, pos)
			State.StopDig = if alive > MAX_ANTS then true else nil
			direction = Ants.GetDirection(pos, State.Humanoid.WalkSpeed, zones) or Vector3.zero
			place_sprinkler(pos, now)
		end
		State.Humanoid:Move(direction, false)

		if now >= next_info then
			next_info = now + 1
			score = math.max(score, read_board(toy, "ScoreBoard") or 0)
			round = math.max(round, read_board(toy, "RoundBoard") or 0)
			use_materials()

			const text = `{NAME}: wave {round}, score {score}`
			if text ~= status then
				status = text
				console.Status(true, text)
			end
		end
	end

	State.StopDig = nil
	State.SprinklersField = nil

	const died = State.Humanoid.Health <= 0
	if not died then
		State.Humanoid:Move(Vector3.zero, false)
		if not is_running() then
			return
		end
		Walk.WaitUntilLanded(State.Character, State.Humanoid)
	end

	--the last kills and the window need a moment to arrive
	WaitWhile(function()
		return not Context.Cancelled and get_window() == nil
	end, 6)

	-- stylua: ignore
	console.Log(`{NAME} ended{if died then " because you died" else ""}, wave {round}, score {score}, {math.max(0, get_kills() - kills)} Fire Ants defeated`)

	if choose_amulet() then
		const notify = assert(State.Notify)
		notify(
			"New Ant Amulet",
			"Choose which one to keep. Atlas waits for that before the next Ant Challenge. Turn on Auto Keep Old to always keep your old one.",
			{ Persistent = true }
		)
	end
end

const function start(toy: Instance, platform: Vector3): boolean
	const console = assert(State.Console)
	console.Status(true, `Going to the {NAME}`)

	if not go_to(NAME, platform) then
		return if Context.Cancelled or State.Humanoid.Health <= 0 then false else failed("couldn't get to it")
	end

	WaitWhile(function()
		const humanoid = State.Humanoid
		return not Context.Cancelled and humanoid.Health > 0 and humanoid.Health < humanoid.MaxHealth * 0.9
	end, 15)

	if Context.Cancelled or State.Humanoid.Health <= 0 or get_busy(toy) then
		return false
	end
	Remotes.Button("Toys", false, Player, toy)

	--it teleports us into the field, without that it's the challenge of someone else
	const started = WaitWhile(function()
		return not (get_busy(toy) and (State.Root.Position - platform).Magnitude > 12 and Ants.IsInside(State.Root.Position, 15))
			and State.Humanoid.Health > 0
	end, 8)

	if State.Humanoid.Health <= 0 then
		return false
	elseif not started then
		return failed("couldn't start it")
	end

	fails = 0
	last_notice = nil
	console.Log(`Started the {NAME}`)
	play(toy)
	return false
end

Manager.Add("ant_challenge", function()
	const now = os.clock()
	if now < next_try then
		return true
	end
	next_try = now + CHECK_INTERVAL

	const quest = get_quest()
	if not StateConfig.ant and not quest then
		return true
	end

	const toy, platform = get_toy(NAME)
	if not toy then
		return wait_for("it isn't in this server", FAIL_COOLDOWN)
	elseif State.Bees < MIN_BEES then
		return wait_for(`you need {MIN_BEES} bees`, FAIL_COOLDOWN)
	elseif choose_amulet() then
		return wait_for("choose an Ant Amulet first, or turn on Auto Keep Old", CHECK_INTERVAL)
	elseif get_busy(toy) then
		return true
	end

	const data = Remotes.Cache()
	if get_passes() < 1 then
		const dispenser = get_dispenser(data)
		if dispenser then
			return get_pass(dispenser)
		end

		return wait_for(
			if StateConfig.ant_buy_pass
				then "no Ant Passes and not enough Tickets, waiting for the free one"
				else "no Ant Passes, waiting for the free one. Auto Buy Ant Pass gets more for 10 Tickets each",
			10
		)
	elseif Toys.GetCooldown(NAME, toy, data) > 0 then
		return true
	end

	if quest then
		const console = assert(State.Console)
		console.Log(`Doing the {NAME} for {quest.Title}: {quest.Description}`)
	end
	return start(toy, platform)
end, { "Passive" })

Manager.EnabledTasks.ant_challenge = true

const FlowersToggle = require("@s/listeners/events/flowers")
const function refresh()
	next_try = 0
	fails = 0
	last_notice = nil
end

Config.OnChange("ant", function()
	FlowersToggle()
	refresh()
end)

for _, name in { "ant_buy_pass", "amulet_ant_old" } do
	Config.OnChange(name, refresh)
end

return nil
