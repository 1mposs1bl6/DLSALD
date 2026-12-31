const Manager = require("@s/core/manager")
const State = require("@s/state")

const Bucket = require("@s/listeners/state").Items.Lob
const Lobs = require("@s/features/lobs")

const WaitWhile = require("@s/services").WaitWhile
const FarmParticle = require("@s/movement").FarmParticle

const GetField = require("@s/listeners/get_item_field")
const CheckRange = require("@s/tasks/farm/utils/check_range")
const Hit = require("@s/tasks/farm/utils/hit")

Manager.Add("lobs", function(context)
	if not next(Bucket) then
		Manager.EnabledTasks.lobs = nil
		return true
	end

	-- stylua: ignore start
	const field = State.FieldName
	if not field then return false end
	-- stylua: ignore end

	const root = State.Root
	const start_pos = root.Position
	const walk_speed = State.Humanoid.WalkSpeed

	local id
	local nearest, nearestd
	local best_prio = -1

	for i, data in Bucket do
		const prio = Lobs.GetPriority(data.Icon)
		if not prio then
			Bucket[i] = nil
			continue
		end

		const pos = Lobs.GetSpot(data, start_pos, walk_speed)
		if not pos then
			continue
		end

		if pos ~= data.Pos then
			data.Pos = pos
			data.Field = nil
		end

		if GetField(pos, data, Bucket, i) ~= field then
			continue
		end

		const dx = pos.X - start_pos.X
		const dz = pos.Z - start_pos.Z
		const distance = dx * dx + dz * dz

		if
			prio < best_prio
			or (prio == best_prio and nearestd and distance >= nearestd)
			or not CheckRange(pos, context.Origin, context.Range)
			or context.Avoid and Hit(context.Avoid, start_pos, pos)
		then
			continue
		end

		id = i
		nearest = pos
		best_prio = prio
		nearestd = distance
	end

	if nearest and id then
		if not FarmParticle(nearest, 4, Bucket, id) then
			return false
		end

		--it's caught on the way down, or the next landing is picked after a bounce
		WaitWhile(function()
			const data = if id ~= nil then Bucket[id] else nil
			return not context.Cancelled
				and not context.Cancelled2
				and data ~= nil
				and Lobs.GetSpot(data, root.Position, walk_speed) == nearest
		end, 4)
	end

	return not context.Cancelled and not context.Cancelled2
end, { "NoFarm" })
return nil
