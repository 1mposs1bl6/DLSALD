const Manager = require("@s/core/manager")
const State = require("@s/state")

const StateConfig = require("@s/core/config").State
const FarmParticle = require("@s/movement").FarmParticle

const Bucket = require("@s/listeners/state").Items.Precise
const Precise = require("@s/features/precise")
const GetBagPercentage = require("@s/features/instant_convert").GetBagPercentage

const GetMesh = require("@s/movement/pathfinding/mesh_cache")
const GetPath = require("@s/movement/pathfinding").GetPath
const GetBuffInfo = require("@s/remotes").GetBuffInfo

const function wants_convert(): boolean
	return StateConfig.convert_precise_stand and GetBagPercentage() >= StateConfig.convert_precise_stand_at
end

--- Getting shot collects every ability token, also the boosts which summon a Scorching Star
const function wants_boosts(): boolean
	return StateConfig.precise_mark_stand and not GetBuffInfo("Scorching Star Aura")
end

Manager.Add("precise", function(context)
	const data = context.Precise
	context.Precise = nil

	const field = State.FieldName
	if not data or not field then
		return true
	end

	const priority = Manager.Priorities.precise_avoid

	if data.Action == "Mark" then
		const field_pos = State.FieldPosition
		const field_size = State.FieldSize
		const id = data.ID
		const target = if id then Bucket[id] else nil

		if not field_pos or not field_size or not id or not target then
			return true
		end

		const mesh = GetMesh(field_pos, field_size, context.Avoid)
		const waypoints = GetPath(State.Root.Position, target.Position, nil, nil, mesh.Waypoints, mesh.Connections)

		if context.Cancelled or context.Cancelled2 then
			return false
		elseif not waypoints then
			--don't try again
			target.Stepped = math.huge
			return true
		end

		for _, point in waypoints do
			if not FarmParticle(point.Position, 4, Bucket, id) then
				return false
			end
		end

		if not Precise.StandOn(context, id, 0.25) then
			return false
		end

		if
			wants_convert()
			or wants_boosts()
			or StateConfig.convert_precise_stand and not GetBuffInfo("Scorching Star Aura")
		then
			context.Priority = priority
			Precise.StandOn(context, id, math.huge)
		end
		return true
	end

	if Precise.IsEnabled() then
		const set = Precise.FindSet(context, field)
		if set then
			if Precise.NeedsStacks() then
				context.Priority = priority
			end

			--check for more sets before going to other things
			return not Precise.WalkSet(context, set, field) and not context.Cancelled and not context.Cancelled2
		end
	end

	if wants_convert() or wants_boosts() then
		const id = Precise.FindNearest(context, field)
		if id then
			context.Priority = priority

			const done = Precise.StandOn(context, id, math.huge, function()
				return Precise.IsEnabled() and Precise.NeedsStacks() and Precise.FindSet(context, field) ~= nil
			end)

			if done then
				return false
			end
		end
	end

	return not context.Cancelled and not context.Cancelled2
end, { "NoFarm" })
return nil
