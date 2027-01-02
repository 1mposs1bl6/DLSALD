--- Field boosts from boosters, dice and Glitter. Each of them lasts 15 minutes and stacks up to 4 times
const StateConfig = require("@s/core/config").State
const Remotes = require("@s/remotes")
const Field = require("@s/movement/field")
const FieldNames = Field.FieldNames
const FieldAvailable = require("@s/features/field_available")

const MIN_TIME_LEFT = 20

export type Boost = {
	read Field: string,
	read Level: number,
	read TimeLeft: number,
}

--- How strong the boost of a field is, 0 if it has none
const function Get(field: string): (number, number)
	const tile = Remotes.GetBuffTile(`{field} Boost`)
	if not tile then
		return 0, 0
	end

	const time_left = tile.TimerDur - (workspace:GetServerTimeNow() - tile.TimerStart)
	return if time_left > 0 then tile.Combo else 0, math.max(0, time_left)
end

--- The selected field always counts, we're there anyway
const function IsAllowed(field: string): boolean
	return FieldNames[field] == true and (field == StateConfig.field or not StateConfig.boosters_fields_bl[field])
end

--- The strongest boost we can farm in
const function GetBest(min_level: number): Boost?
	local best: Boost?

	for field in FieldNames do
		if not IsAllowed(field) then
			continue
		end

		const level, time_left = Get(field)
		if level < min_level or time_left < MIN_TIME_LEFT or not FieldAvailable(field) then
			continue
		end

		const selected = field == StateConfig.field
		if
			not best
			or level > best.Level
			or level == best.Level and best.Field ~= StateConfig.field and (selected or time_left > best.TimeLeft)
		then
			best = { Field = field, Level = level, TimeLeft = time_left }
		end
	end
	return best
end

return {
	Get = Get,
	IsAllowed = IsAllowed,
	GetBest = GetBest,
}
