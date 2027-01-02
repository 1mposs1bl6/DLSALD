const Types = require("@s/types")
const Manager = require("@s/core/manager")

const Config = require("@s/core/config")
const StateConfig = Config.State

const State = require("@s/state")
const Context = State.Context
const RunService = require("@s/services").RunService

const Field = require("@s/movement/field")
const WaitUntilLanded = require("@s/movement/walk").WaitUntilLanded
const GetBagPercentage = require("@s/features/instant_convert").GetBagPercentage

const Farm = require("@s/tasks").Farm
const CollectLoot = require("@s/features/collect_loot")
const ClampToField = require("@s/features/clamp_to_field")
const Runes = require("@s/features/runes")
const Dodge = require("@s/features/dodge")

const Anomalies = require("@s/features/anomalies")
const Bamboo = require("@s/features/anomalies/bamboo")
const Beams = require("@s/features/anomalies/beams")
const Brambles = require("@s/features/anomalies/brambles")

--pollen only counts if it's collected right next to a shoot
const FARM_RANGE = 12

--they take about 3 minutes
const MAX_TIME = 600
const EMPTY_TIME = 15

const LOOT_TIME = 25
const LOOT_WAIT = 8

--a full bag can't collect any pollen
const FULL_BAG = 99
const CONVERT_INTERVAL = 10

type AnomalyStep = () -> ()

local status: string?
local summary: string?
local playing: Types.AnomalyName?

const function set_status(text: string)
	if text ~= status then
		status = text
		const console = assert(State.Console)
		console.Status(true, text)
	end
end

const function create_options(): Types.Context
	return {
		SkipMask = true,
		SkipMats = true,
		SkipConvert = true,
		SkipStatus = true,
	}
end

--- Collects pollen near `pos`, or anywhere in the field without it
const function farm_at(options: Types.Context, pos: Vector3?, range: number?)
	--Brambles start at the edge, where there are no flowers on the other side
	options.Origin = if pos then ClampToField(pos) else nil
	options.Range = if pos then range or FARM_RANGE else nil
	options.SkipConvert = GetBagPercentage() < FULL_BAG
	Farm(options)
end

const function play_brambles(folder: Instance): AnomalyStep
	const options = create_options()
	local current: Instance?
	Brambles.Reset()

	--waves, thorns and moving brambles come faster than one step of the farm takes
	const function watch()
		const pos = State.Root.Position
		if Dodge.GetDanger(pos.X, pos.Z, Brambles.GetZones(folder)) > 0 then
			Context.Cancelled2 = true
		end
	end

	return function()
		const target = Brambles.Find(folder, current)
		const level = Brambles.GetLevel(folder)
		current = if target then target.Model else nil

		summary = `the Rosebud got to level {level}`
		set_status(`Rosebud lvl {level}: {if target then `clearing a {target.Name}` else "waiting for Brambles"}`)

		const root, humanoid = State.Root, State.Humanoid
		const center, size = State.FieldPosition, State.FieldSize

		if center and size and Field.Find(root.Position) == "Rose Field" then
			const pos = root.Position
			const zones = Brambles.GetZones(folder)

			if Dodge.GetDanger(pos.X, pos.Z, zones) > 0 then
				const direction = Brambles.GetDirection(target, pos, humanoid.WalkSpeed, zones, center, size)
				--the default controls stop us every frame before this
				RunService.PreRender:Wait()
				humanoid:Move(direction or Vector3.zero, false)
				return
			end
		end

		options.Avoid = Brambles.GetAvoid(folder)
		const watcher = RunService.Heartbeat:Connect(watch)
		farm_at(options, if target then target.Pos else nil, if target then target.Range else nil)
		watcher:Disconnect()
	end
end

const function play_bamboo(folder: Instance): AnomalyStep
	const options = create_options()
	local current: Instance?
	local climb_failed = false

	return function()
		const target = Bamboo.Find(folder, current)
		current = if target then target.Model else nil
		summary = `{Bamboo.CountGrown(folder)} shoots are grown`

		if target then
			climb_failed = false
			set_status(`Growing a Bamboo Shoot ({math.floor((1 - target.Left) * 100)}%)`)
			farm_at(options, target.Pos)
			return
		end

		if
			StateConfig.anomaly_climb
			and not climb_failed
			and Bamboo.GetItem()
			and Field.Find(State.Root.Position) == "Bamboo Field"
		then
			set_status("Climbing the Bamboo Shoots")
			climb_failed = not Bamboo.Climb(folder)

			if climb_failed and not Context.Cancelled and folder.Parent then
				const console = assert(State.Console)
				console.Warn("Couldn't get to the item above the Bamboo Shoots")
			end
			return
		end

		set_status("Waiting for new Bamboo Shoots")
		farm_at(options)
	end
end

const function play_beams(folder: Instance): AnomalyStep
	--only for walking back to the field and converting, the rest of the time we have to dodge
	const options = create_options()
	options.NoFarm = true
	options.LootOnly = true
	options.SkipFlower = true
	options.SkipSprinklers = true

	local next_convert = 0
	Beams.Reset()

	return function()
		const root, humanoid = State.Root, State.Humanoid
		const level = Beams.GetLevel(folder)
		summary = `the Sunflower Beams got to level {level}`
		set_status(`Sunflower Beams lvl {level}`)

		if Field.Find(root.Position) ~= "Sunflower Field" then
			if WaitUntilLanded(State.Character, humanoid) then
				farm_at(options, Beams.GetPosition(folder))
			end
			return
		end

		if GetBagPercentage() >= FULL_BAG and os.clock() >= next_convert then
			next_convert = os.clock() + CONVERT_INTERVAL
			farm_at(options, root.Position)
			return
		end

		const center, size = State.FieldPosition, State.FieldSize
		if not center or not size then
			return
		end

		--the default controls stop us every frame before this
		RunService.PreRender:Wait()
		const direction = Beams.GetDirection(folder, root.Position, humanoid.WalkSpeed, center, size)
		humanoid:Move(direction or Vector3.zero, false)
	end
end

const PLAY: { [Types.AnomalyName]: (Instance) -> AnomalyStep } = {
	Brambles = play_brambles,
	Bamboo = play_bamboo,
	Beams = play_beams,
}

const function play(anomaly: Types.Anomaly)
	const console = assert(State.Console)
	const folder, field = anomaly.Folder, anomaly.Field

	status, summary = nil, nil
	Field.Set(field, true)

	const step = PLAY[anomaly.Name](folder)
	const started = os.clock()
	local last_active = started

	while RunService.Heartbeat:Wait() and not Context.Cancelled and State.Humanoid.Health > 0 and folder.Parent do
		const now = os.clock()
		if #folder:GetChildren() > 0 then
			last_active = now
		end

		if now - started > MAX_TIME or now - last_active > EMPTY_TIME then
			console.Warn(anomaly.Title, "didn't end, going back to farming")
			Anomalies.Ignore(folder)
			return
		end

		step()
	end

	if State.Humanoid.Health <= 0 then
		if folder.Parent and Anomalies.Died(folder) then
			console.Warn("Defeated too often by", anomaly.Title .. ", skipping this one")
		end
		return
	elseif Context.Cancelled then
		return
	end

	console.Log(anomaly.Title, "ended" .. (if summary then `, {summary}` else ""))

	if StateConfig.anomaly_loot then
		set_status(`Collecting loot from {anomaly.Title}`)
		CollectLoot(field, LOOT_TIME, LOOT_WAIT, true)
	end
end

Manager.Add("anomalies", function()
	const anomaly = Anomalies.Find()
	if anomaly then
		playing = anomaly.Name
		play(anomaly)
		playing = nil
		return false
	end

	if StateConfig.anomalies and StateConfig.anomaly_runes then
		--nil if there was nothing to do
		if Runes.Activate("no quest needed", Anomalies.GetFields()) ~= nil then
			return false
		end
	end
	return true
end)

const Toggle = require("@s/listeners/events/anomalies")
Toggle()

for _, name in { "anomalies", "anomaly_brambles", "anomaly_beams", "anomaly_bamboo" } do
	Config.OnChange(name, function()
		Toggle()

		const t1 = State.Task1
		if playing and t1 and t1.Name == "anomalies" and not Anomalies.IsWanted(playing) then
			Context.Cancelled = true
		end
	end)
end

return nil
