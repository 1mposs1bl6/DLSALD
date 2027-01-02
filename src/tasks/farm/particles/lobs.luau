const Types = require("@s/types")
const Manager = require("@s/core/manager")
const State = require("@s/state")

const Bucket = require("@s/listeners/state").Items.Lob
const Lobs = require("@s/features/lobs")

const Route = require("@s/tasks/farm/falling/route")

const function get_target(id: Types.LobId, data: Types.LobData): (Vector3?, number, number)
	const prio = Lobs.GetPriority(data.Icon)
	if not prio then
		Bucket[id] = nil
		return nil, 0, 0
	end

	const pos, land = Lobs.GetSpot(data, State.Root.Position, State.Humanoid.WalkSpeed)
	if not pos then
		return nil, 0, 0
	end

	data.Land = land
	if pos ~= data.Pos then
		data.Pos = pos
		data.Field = nil
	end

	--a lob which is only for a quest has no priority
	return pos, land, math.max(prio, 0.5)
end

Manager.Add("lobs", function(context)
	if not next(Bucket) then
		Manager.EnabledTasks.lobs = nil
		return true
	end

	-- stylua: ignore start
	const field = State.FieldName
	if not field then return false end
	-- stylua: ignore end

	return Route(context, Bucket, field, get_target, 16, true)
end, { "NoFarm" })
return nil
