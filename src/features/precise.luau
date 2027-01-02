const Types = require("@s/types")
const State = require("@s/state")
const StateConfig = require("@s/core/config").State
const GetBuffInfo = require("@s/remotes").GetBuffInfo

const Items = require("@s/listeners/state").Items
const Bucket = Items.Precise

const CheckRange = require("@s/tasks/farm/utils/check_range")
const Hit = require("@s/tasks/farm/utils/hit")

const Services = require("@s/services")
const PreRender = Services.RunService.PreRender
const clock = os.clock

--- Every Target Practice token makes 3 targets, only activating all 3 of the same token gives Precision
export type PreciseSet = {
	read FEID: number,
	read IDs: { number },
	--- If something was in the way
	Failed: boolean?,
}

const SET_SIZE = 3
const MAX_STACKS = 10

--game uses 4.25 studs, a bit less because the server sees us with a delay
const TARGET_RANGE = 3.25

--how long to stay on a target if the server doesn't confirm it earlier, it doesn't check in every frame
const STAND_TIME = 0.15
const LAST_STAND_TIME = 0.25

--go back if it still isn't confirmed after this
const CONFIRM_TIME = 0.4

--only start a new set if there's some time left
const START_SLACK = 0.15

const Sets: { PreciseSet } = {}
local current: PreciseSet?

--- `Walking`: other new targets shouldn't interrupt us. `Maintain`: RBC wants stacks in this round
const Status = { Walking = false, Maintain = false }

--- If sets should be walked over
const function IsEnabled(): boolean
	return StateConfig.precise or Status.Maintain
end

const function remove_old_sets()
	for i = #Sets, 1, -1 do
		local found = false
		for _, id in Sets[i].IDs do
			if Bucket[id] then
				found = true
				break
			end
		end

		if not found then
			if current == Sets[i] then
				current = nil
			end
			table.remove(Sets, i)
		end
	end
end

--- The same bee can have two sets at once with duped tokens, but the ids of a set are always next to each other
const function belongs_to(set: PreciseSet, id: number, feid: number): boolean
	if set.FEID ~= feid or #set.IDs >= SET_SIZE then
		return false
	end

	for _, other in set.IDs do
		if math.abs(other - id) >= SET_SIZE then
			return false
		end
	end
	return true
end

--- Returns true if all targets of the token are there
const function Add(data: Types.TargetEventData, field: string, duration: number): boolean
	const now = clock()
	const id = data.ID
	remove_old_sets()

	Bucket[id] = {
		Field = field,
		Position = data.Pos,
		--the game shows the shot 0.3s before the end
		Shot = now + duration - 0.3,
		End = now + math.max(duration, 2.5),
		Mark = data.Mark,
	}

	for _, set in Sets do
		if belongs_to(set, id, data.FEID) then
			table.insert(set.IDs, id)
			return #set.IDs == SET_SIZE
		end
	end

	table.insert(Sets, { FEID = data.FEID, IDs = { id } })
	return false
end

--- `first_id`: sent by the game when a set is done
const function Finish(first_id: number)
	for id = first_id, first_id + SET_SIZE - 1 do
		const target = Bucket[id]
		if target then
			target.Touched = true
		end
	end
end

--- If the Precision stacks aren't full or run out soon
const function NeedsStacks(): boolean
	const started, combo = GetBuffInfo("Precision")
	return not (
		started
		and combo
		and combo >= MAX_STACKS
		and workspace:GetServerTimeNow() - started <= 40
	)
end

--- If there's enough time left on the stacks to use new sets for Precise Marks
const function WantsMark(): boolean
	const started, combo = GetBuffInfo("Precision")
	if
		not StateConfig.precise_mark
		or Status.Maintain
		or not started
		or combo ~= MAX_STACKS
		or workspace:GetServerTimeNow() - started >= 30
	then
		return false
	end

	--with 3 marks during scorching, all targets are better
	if StateConfig.scorching and GetBuffInfo("Scorching Star Aura") then
		local count = 0
		for _ in Items.PreciseMark do
			count += 1
		end
		return count < 3
	end
	return true
end

--- Only the farthest target can be activated for a Precise Mark. Returns nil if that isn't possible anymore
const function GetMark(set: PreciseSet): number?
	if #set.IDs < SET_SIZE then
		return nil
	end

	local mark: number?
	for _, id in set.IDs do
		const target = Bucket[id]
		if not target then
			return nil
		elseif target.Mark then
			mark = id
		elseif target.Touched then
			return nil
		end
	end
	return mark
end

--- Fastest order for the targets which are left. Returns nil if there isn't enough time for all of them
const function get_route(
	set: PreciseSet,
	context: Types.Context,
	field: string,
	slack: number
): ({ number }?, number)
	if set.Failed or #set.IDs < SET_SIZE then
		return nil, 0
	end

	const now = clock()
	const left: { number } = {}

	for _, id in set.IDs do
		const target = Bucket[id]
		if not target or target.Field ~= field then
			return nil, 0
		elseif context.XFlame and not CheckRange(target.Position, context.Origin, context.Range) then
			return nil, 0
		end

		const stepped = target.Stepped
		if not target.Touched and (not stepped or now - stepped > CONFIRM_TIME) then
			table.insert(left, id)
		end
	end

	const count = #left
	if count == 0 then
		return nil, 0
	end

	const speed = math.max(State.Humanoid.WalkSpeed, 1)
	const avoid = context.Avoid
	const order: { number } = {}
	const used: { [number]: boolean? } = {}

	local best: { number }?
	local best_time = math.huge

	const function search(from: Vector3, time: number)
		if time >= best_time then
			return
		elseif #order == count then
			best = table.clone(order)
			best_time = time
			return
		end

		for _, id in left do
			const target = Bucket[id]
			if used[id] or not target then
				continue
			end

			const pos = target.Position
			const distance = Vector3.new(pos.X - from.X, 0, pos.Z - from.Z).Magnitude
			const arrival = time + math.max(distance - TARGET_RANGE, 0) / speed

			if now + arrival + slack > target.Shot or avoid and Hit(avoid, from, pos) then
				continue
			end

			used[id] = true
			table.insert(order, id)
			search(pos, arrival + STAND_TIME)
			table.remove(order)
			used[id] = nil
		end
	end

	search(State.Root.Position, 0)
	return best, best_time
end

--- Best set which can still be completed. Stays with the same one until it's done
const function FindSet(context: Types.Context, field: string): PreciseSet?
	remove_old_sets()

	const wants_mark = WantsMark()
	if current and not (wants_mark and GetMark(current)) and get_route(current, context, field, 0) then
		return current
	end
	current = nil

	local best: PreciseSet?
	local best_left, best_time = math.huge, math.huge

	for _, set in Sets do
		if wants_mark and GetMark(set) then
			continue
		end

		const route, time = get_route(set, context, field, START_SLACK)
		if not route then
			continue
		end

		const left = #route
		if left < best_left or left == best_left and time < best_time then
			best = set
			best_left = left
			best_time = time
		end
	end
	return best
end

--- Walks onto a target and stays there until it's activated.
--- `duration`: how long to stay, math.huge for until it's shot
const function StandOn(context: Types.Context, id: number, duration: number, leave: (() -> boolean)?): boolean
	const humanoid, root = State.Humanoid, State.Root
	const started = clock()

	local dt = 1 / 60
	local last, stuck = root.Position, 0
	local entered: number?

	while not context.Cancelled and not context.Cancelled2 and humanoid.Health > 0 do
		const target = Bucket[id]
		const now = clock()

		if not target or now >= target.End then
			return duration == math.huge and entered ~= nil
		elseif target.Touched and duration ~= math.huge or leave and leave() then
			return true
		end

		const pos, player_pos = target.Position, root.Position
		const offset = Vector3.new(pos.X - player_pos.X, 0, pos.Z - player_pos.Z)
		const distance = offset.Magnitude

		if distance <= TARGET_RANGE then
			entered = entered or now
			target.Stepped = now

			if now - entered >= duration then
				return true
			end
		else
			entered = nil
		end

		--slower at the end, so it doesn't run past the target when the game lags
		const power = math.min(distance / (humanoid.WalkSpeed * dt), 1)
		humanoid:Move(if distance > 0.3 then offset.Unit * power else Vector3.zero, false)
		dt = math.clamp(PreRender:Wait(), 1 / 240, 0.2)

		if entered or now - started < 0.2 or (root.Position - last).Magnitude >= 0.1 then
			last = root.Position
			stuck = 0
		else
			stuck += dt
			if stuck > 0.1 then
				return false
			end
		end
	end
	return false
end

--- Walks over all targets of one token. Returns false if it couldn't be done
const function WalkSet(context: Types.Context, set: PreciseSet, field: string): boolean
	current = set
	Status.Walking = true
	local walked = false

	while true do
		const route = get_route(set, context, field, 0)
		if not route then
			break
		end

		if not StandOn(context, route[1], if #route == 1 then LAST_STAND_TIME else STAND_TIME) then
			walked = false

			--targets can also expire on the way
			if not context.Cancelled and not context.Cancelled2 and Bucket[route[1]] then
				set.Failed = true
			end
			break
		end
		walked = true
	end

	Status.Walking = false
	return walked
end

--- Closest target we can still reach, from any token. Only for standing in it when it's shot
const function FindNearest(context: Types.Context, field: string): number?
	const now = clock()
	const speed = math.max(State.Humanoid.WalkSpeed, 1)
	const start_pos = State.Root.Position

	local nearest: number?
	local nearest_distance = math.huge

	for id, target in Bucket do
		const pos = target.Position
		const distance = Vector3.new(pos.X - start_pos.X, 0, pos.Z - start_pos.Z).Magnitude

		if
			target.Field == field
			and distance < nearest_distance
			and now + distance / speed + START_SLACK <= target.Shot
			and not (context.XFlame and not CheckRange(pos, context.Origin, context.Range))
			and not (context.Avoid and Hit(context.Avoid, start_pos, pos))
		then
			nearest = id
			nearest_distance = distance
		end
	end
	return nearest
end

return {
	Sets = Sets,
	Status = Status,

	Add = Add,
	Finish = Finish,

	IsEnabled = IsEnabled,
	NeedsStacks = NeedsStacks,
	WantsMark = WantsMark,
	GetMark = GetMark,

	FindSet = FindSet,
	FindNearest = FindNearest,
	StandOn = StandOn,
	WalkSet = WalkSet,
}
