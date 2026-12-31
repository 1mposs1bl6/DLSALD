const Manager = require("@s/core/manager")
const State = require("@s/state")
const StateConfig = require("@s/core/config").State

const Bucket = require("@s/listeners/state").Items.Precise
const Precise = require("@s/features/precise")
const CheckRange = require("@s/tasks/farm/utils/check_range")

--other targets of the same token can't be activated for a Precise Mark
const AVOID_RANGE = 8

Manager.Add("precise_avoid", function(context)
	if not next(Bucket) then
		Manager.EnabledTasks.precise_avoid = nil
		Manager.EnabledTasks.precise_maintain = nil
		Manager.EnabledTasks.precise = nil
		return false
	end

	-- stylua: ignore start
	const field = State.FieldName
	if not field then return false end
	-- stylua: ignore end

	if StateConfig.precise and Precise.WantsMark() then
		const speed = State.Humanoid.WalkSpeed
		const start_pos = State.Root.Position

		local nearest: number?
		local nearest_distance = math.huge

		for _, set in Precise.Sets do
			const id = Precise.GetMark(set)
			const mark = if id then Bucket[id] else nil

			if not id or not mark or mark.Field ~= field then
				continue
			end

			const avoid = context.Avoid or {}
			context.Avoid = avoid

			for _, other in set.IDs do
				const target = Bucket[other]
				if target and other ~= id then
					avoid[target.Position] = AVOID_RANGE
				end
			end

			const pos = mark.Position
			const distance = Vector3.new(pos.X - start_pos.X, 0, pos.Z - start_pos.Z).Magnitude

			if
				not mark.Touched
				and not mark.Stepped
				and distance < nearest_distance
				and os.clock() + distance / speed + 0.2 <= mark.Shot
				and not (context.XFlame and not CheckRange(pos, context.Origin, context.Range))
			then
				nearest = id
				nearest_distance = distance
			end
		end

		if nearest then
			context.Precise = { Action = "Mark", ID = nearest }
			return true
		end
	end

	context.Precise = { Action = "Set" }
	return true
end, { "NoFarm" })
return nil
