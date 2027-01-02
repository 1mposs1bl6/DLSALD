const Types = require("@s/types")
const State = require("@s/state")
const RunService = require("@s/services").RunService

return function<K, V>(
	context: Types.Context,
	bucket: { read [K]: V? },
	id: K,
	target: Vector3,
	range_sq: number,
	disable_movement: boolean?
): boolean
	const root, humanoid = State.Root, State.Humanoid
	const item: any = bucket[id]

	--a lob which was missed or hit by someone lands somewhere else
	const function changed(): boolean
		return item ~= nil
			and item.Land ~= nil
			and bucket[id] ~= nil
			and (bucket[id] ~= item or os.clock() > item.Land + 0.3)
	end

	local last = root.Position

	const start = os.clock()
	local stuck = 0

	while true do
		if context.Cancelled or context.Cancelled2 or not bucket[id] then
			return false
		elseif changed() then
			return true
		end

		const position = root.Position
		const dx = target.X - position.X
		const dz = target.Z - position.Z
		const distance = dx * dx + dz * dz

		if distance < range_sq then
			break
		end

		humanoid:Move(Vector3.new(dx, 0, dz).Unit, false)
		const dt = RunService.PreRender:Wait()

		const current = root.Position
		const step = current - last

		if os.clock() - start > 0.2 and step:Dot(step) < 0.01 then
			stuck += dt
			if stuck > 0.1 then
				return true
			end
		else
			last = current
			stuck = 0
		end
	end

	while not context.Cancelled and not context.Cancelled2 and bucket[id] and not changed() do
		if disable_movement then
			humanoid:Move(Vector3.zero, false)
			RunService.PreRender:Wait()
		else
			RunService.Heartbeat:Wait()
		end
	end

	return true
end
