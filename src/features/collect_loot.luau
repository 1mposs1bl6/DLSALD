const Types = require("@s/types")
const Items = require("@s/listeners/state").Items

const State = require("@s/state")
const Context = State.Context

const RunService = require("@s/services").RunService
const Farm = require("@s/tasks").Farm

--- Collects items which were dropped anywhere in the field.
--- Takes up to `max_time` seconds, stops early after `wait_time` seconds without any
--- or `done_time` seconds after everything was collected
return function(field: string, max_time: number, wait_time: number, treats: boolean?, done_time: number?)
	const bucket = assert(Items.Field[field])
	const end_time = os.clock() + max_time
	local last_loot = os.clock()
	local limit = wait_time

	const options: Types.Context = {
		NoFarm = true,
		LootOnly = true,
		LootTreats = treats,
		IgnorePrioBuff = true,
		IgnoreTokenLink = true,

		SkipFlower = true,
		SkipMask = true,
		SkipMats = true,
		SkipConvert = true,
		SkipSprinklers = true,
		SkipStatus = true,
	}

	while RunService.Heartbeat:Wait() and not Context.Cancelled and os.clock() < end_time do
		if next(bucket.Sticker) or next(bucket.ItemToken) or treats and next(bucket.TreatToken) then
			last_loot = os.clock()
			limit = done_time or wait_time
		elseif os.clock() - last_loot > limit then
			break
		end

		Farm(options)
	end
end
