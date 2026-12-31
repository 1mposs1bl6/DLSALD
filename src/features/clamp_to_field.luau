const State = require("@s/state")

--- Closest position with flowers, for targets which are at the edge or outside of the current field
return function(pos: Vector3): Vector3
	const center, size = State.FieldPosition, State.FieldSize
	if not center or not size then
		return pos
	end

	const x, z = size.X / 2, size.Z / 2
	return Vector3.new(
		math.clamp(pos.X, center.X - x, center.X + x),
		center.Y,
		math.clamp(pos.Z, center.Z - z, center.Z + z)
	)
end
