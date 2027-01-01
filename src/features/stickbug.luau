const Types = require("@s/types")
const StateConfig = require("@s/core/config").State

const Manager = require("@s/core/manager")
const EnabledTasks = Manager.EnabledTasks

const Services = require("@s/services")
const HttpService = Services.HttpService
const Player = Services.LocalPlayer

const Remotes = require("@s/remotes")
const Field = require("@s/movement/field")
const FieldAvailable = require("@s/features/field_available")
const Bucket = require("@s/listeners/state").Items.StickBug

const SAVE_PATH = `atlas/_stickbug_{Player.UserId}.json`
const DAY = 86400

--the game's day starts at 6:00 UTC (see ReplicatedStorage.CentralTime)
const DAY_OFFSET = 21600

const CHALLENGE_TIME = 600
const FREE_COOLDOWN = 129600
const TICKET_COST = 50

const BOSS_NAME = "Stick Bug"
const TOTEM_NAME = "Defense Totem"

--parts of the text of his options
const OPTIONS: { [StickBugEntry]: string } = {
	Free = "free entry",
	Paid = "Pay 50 Tickets",
}

export type StickBugEntry = "Free" | "Paid"

export type StickBugTarget = {
	read Field: string,
	read Level: number,
	--- These are nil while he's on his way to the next field
	read Model: Instance?,
	read Root: BasePart?,
	read Health: number?,
}

export type StickBugTotem = {
	read Instance: Instance,
	read Field: string,
	read Pos: Vector3,
}

const Challenge: {
	EndTime: number,
	Field: string?,
	Level: number,
	Score: number,
	--- If we started it. Set before talking to him
	Own: boolean,
} = {
	EndTime = 0,
	Level = 1,
	Score = 0,
	Own = false,
}

const Paid = { Day = 0, Amount = 0 }

--totems which couldn't be destroyed
const ignored: { [Instance]: boolean? } = setmetatable({}, { __mode = "k" }) :: any

if isfile(SAVE_PATH) then
	const ok, content = pcall(function()
		return HttpService:JSONDecode(readfile(SAVE_PATH))
	end)

	if ok and type(content) == "table" and type(content.Day) == "number" and type(content.Amount) == "number" then
		Paid.Day = content.Day
		Paid.Amount = content.Amount
	end
end

const function PaidToday(): number
	const day = math.floor((workspace:GetServerTimeNow() - DAY_OFFSET) / DAY)
	if Paid.Day ~= day then
		Paid.Day = day
		Paid.Amount = 0
	end
	return Paid.Amount
end

const function AddPaid()
	Paid.Amount = PaidToday() + 1

	pcall(function()
		writefile(SAVE_PATH, HttpService:JSONEncode(Paid))
	end)
end

--- Which entry can be used right now
const function GetEntry(data: Types.ClientStatCache): StickBugEntry?
	const last = data.SystemTimes and data.SystemTimes.StickBugFreeEntry
	const ready = type(last) ~= "number" or workspace:GetServerTimeNow() - last >= FREE_COOLDOWN

	--the game only accepts tickets while the free entry is on cooldown
	if ready then
		return if StateConfig.stickbug_free then "Free" else nil
	elseif
		StateConfig.stickbug_tickets
		and (data.Eggs.Ticket or 0) >= TICKET_COST
		and PaidToday() < StateConfig.stickbug_max_paid
	then
		return "Paid"
	end
	return nil
end

--- Nymphs are in the same bucket
const function is_boss(instance: Instance): boolean
	return string.sub(instance.Name, 1, #BOSS_NAME) == BOSS_NAME
end

--- The old level can still be there for a moment when the next one appears
const function get_boss(): (Instance?, number)
	local best: Instance?
	local best_level = 0

	for instance in Bucket do
		if is_boss(instance) then
			const level = tonumber(string.match(instance.Name, "%d+")) or 1
			if level > best_level then
				best = instance
				best_level = level
			end
		end
	end
	return best, best_level
end

--- If anyone's challenge is running
const function IsActive(): boolean
	return os.clock() < Challenge.EndTime or get_boss() ~= nil
end

--- Option to pick if his dialog is already open, for example if the player opened it.
--- Never the one for tickets
const function GetOpenOption(): string?
	if not StateConfig.stickbug or IsActive() then
		return nil
	end
	return if GetEntry(Remotes.Cache()) == "Free" then OPTIONS.Free else nil
end

const function get_root(instance: Instance?): BasePart?
	const root = if instance then instance:FindFirstChild("HumanoidRootPart") else nil
	return if root and root:IsA("BasePart") then root else nil
end

--- Returns nil if he isn't somewhere we want to fight him
const function Find(): StickBugTarget?
	if not StateConfig.stickbug or not IsActive() or not Challenge.Own and not StateConfig.stickbug_join then
		return nil
	end

	const running = os.clock() < Challenge.EndTime
	local boss, level = get_boss()

	--the window already shows the next level while the old one is still disappearing
	if running and level < Challenge.Level then
		boss = nil
		level = Challenge.Level
	end

	const root = get_root(boss)
	const field = running and Challenge.Field or (if root then Field.Find(root.Position) else nil)

	if not field or not FieldAvailable(field) then
		return nil
	end

	const humanoid = if boss then boss:FindFirstChildOfClass("Humanoid") else nil
	return {
		Field = field,
		Level = level,
		Model = boss,
		Root = root,
		Health = if humanoid then humanoid.Health else nil,
	}
end

--- Parts to stay away from
const function GetAvoid(boss: BasePart?, distance: number, nymph_distance: number): Types.AvoidMap?
	const avoid: Types.AvoidMap = {}
	if boss and distance > 0 then
		avoid[boss] = distance
	end

	for instance in Bucket do
		const root = if is_boss(instance) then nil else get_root(instance)
		if root then
			avoid[root] = nymph_distance
		end
	end
	return if next(avoid) then avoid else nil
end

--- The game's files don't show where these are, so this only finds them if they're called the same as their tokens
const function FindTotem(): StickBugTotem?
	const instance = workspace:FindFirstChild(TOTEM_NAME, true)
	if not instance or ignored[instance] then
		return nil
	end

	local part: BasePart?
	if instance:IsA("BasePart") then
		part = instance
	else
		const child = instance:FindFirstChildWhichIsA("BasePart", true)
		part = if child and child:IsA("BasePart") then child else nil
	end

	const field = if part then Field.Find(part.Position) else nil
	if not part or not field or not FieldAvailable(field) then
		return nil
	end
	return { Instance = instance, Field = field, Pos = part.Position }
end

const function IgnoreTotem(instance: Instance)
	ignored[instance] = true
end

--- Stops less important tasks if he can be fought right now
const function Refresh()
	EnabledTasks.stickbug = if StateConfig.stickbug then true else nil

	if Find() then
		Manager.CancelTask1("stickbug")
	end
end

const function to_field(text: unknown): string?
	if type(text) == "string" then
		for _, zone in workspace.FlowerZones:GetChildren() do
			if string.find(text, zone.Name, 1, true) then
				return zone.Name
			end
		end
	end
	return nil
end

const function OnEvent(data: any)
	if type(data) ~= "table" then
		return
	end
	const action = data.Action

	if action == "Start" then
		Challenge.EndTime = os.clock() + (tonumber(data.TimeLeft) or CHALLENGE_TIME)
		Challenge.Field = to_field(data.Target)
		Challenge.Level = 1
		Challenge.Score = tonumber(data.Score) or 0
	elseif action == "Close" then
		Challenge.EndTime = 0
	elseif action == "UpdateScore" then
		Challenge.Score = tonumber(data.Score) or Challenge.Score
		return
	elseif action == "UpdateTarget" then
		Challenge.Field = to_field(data.Target) or Challenge.Field
		Challenge.Level = tonumber(data.Level) or Challenge.Level
	else
		return
	end

	Refresh()
end

--- For challenges which were already running before the script started
const function ReadWindow()
	const window = Player.PlayerGui.ScreenGui:FindFirstChild("ChallengeInfo")
	const info: any = if window then window:FindFirstChild("SBChallengeInfo") else nil

	if not info or not info.Visible or os.clock() < Challenge.EndTime then
		return
	end

	--it can still be there after a challenge, but then the time doesn't change anymore
	const before = info.TimeValue.Text
	task.wait(2.5)

	const text = info.TimeValue.Text
	const minutes, seconds = string.match(text, "(%d+):(%d+)$")
	if text == before or not minutes or not seconds or os.clock() < Challenge.EndTime then
		return
	end

	const target = info.TargetValue.Text
	Challenge.EndTime = os.clock() + (tonumber(minutes) or 0) * 60 + (tonumber(seconds) or 0)
	Challenge.Field = to_field(target)
	Challenge.Level = tonumber(string.match(target, "%d+")) or 1
	Challenge.Score = tonumber((string.gsub(info.ScoreValue.Text, "%D", ""))) or 0
	Refresh()
end

return {
	Challenge = Challenge,
	PaidToday = PaidToday,
	AddPaid = AddPaid,
	GetEntry = GetEntry,
	GetOpenOption = GetOpenOption,
	OPTIONS = OPTIONS,

	IsActive = IsActive,
	Find = Find,
	GetAvoid = GetAvoid,
	FindTotem = FindTotem,
	IgnoreTotem = IgnoreTotem,

	Refresh = Refresh,
	OnEvent = OnEvent,
	ReadWindow = ReadWindow,
}
