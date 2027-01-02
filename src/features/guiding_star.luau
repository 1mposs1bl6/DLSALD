--- Finds the field a Guiding Star shines on
const StateConfig = require("@s/core/config").State
const State = require("@s/state")
const Stars = require("@s/listeners/state").Items.Guiding

const Field = require("@s/movement/field")
const FieldNames = Field.FieldNames
const FieldAvailable = require("@s/features/field_available")

const function get_position(instance: Instance): Vector3?
	if instance:IsA("BasePart") then
		return instance.Position
	end
	const part = instance:FindFirstChildWhichIsA("BasePart", true)
	return if part then part.Position else nil
end

--- It can be high above the field
const function find_field(pos: Vector3): string?
	const field = Field.Find(pos)
	if field then
		return field
	end

	for _, area in Field.FieldSearch do
		if pos.X >= area.min.X and pos.X <= area.max.X and pos.Z >= area.min.Z and pos.Z <= area.max.Z then
			return area.name
		end
	end
	return nil
end

--- Stays with the same star while there are several
const function GetField(): string?
	const root_pos = State.Root.Position
	local best: string?
	local best_distance = math.huge

	for instance in Stars do
		const pos = if instance.Parent then get_position(instance) else nil
		const field = if pos then find_field(pos) else nil
		if
			not pos
			or not field
			or not FieldNames[field]
			or StateConfig.guidingfieldsbl[field]
			or not FieldAvailable(field)
		then
			continue
		end

		if field == State.FieldName then
			return field
		end

		const dx, dz = pos.X - root_pos.X, pos.Z - root_pos.Z
		const distance = dx * dx + dz * dz
		if distance < best_distance then
			best = field
			best_distance = distance
		end
	end
	return best
end

return {
	GetField = GetField,
}
