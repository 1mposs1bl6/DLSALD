const State = require("@s/state")
const HorizontalDistanceSquared = require("@s/movement/walk").HorizontalDistanceSquared

--stops it from running between two brambles
const CURRENT_BONUS = 15

export type BrambleTarget = {
	read Model: Instance,
	read Pos: Vector3,
	read Name: string,
}

const function get_number(instance: Instance, name: string): number?
	const value = instance:GetAttribute(name)
	return if type(value) == "number" then value else nil
end

const function get_position(model: Instance): Vector3?
	const top = model:FindFirstChild("Top")
	if top and top:IsA("BasePart") then
		return top.Position
	end

	const part = model:FindFirstChildWhichIsA("BasePart", true)
	return if part then part.Position else nil
end

--- Finds the bramble to collect pollen at.
--- Tenacious ones heal the others and Writhing ones move, after that the closest to the Rosebud is the most dangerous
const function Find(folder: Instance, current: Instance?): BrambleTarget?
	const player_pos = State.Root.Position
	const rosebud = State.FieldPosition or player_pos

	local best: BrambleTarget?
	local best_score = math.huge

	for _, model in folder:GetChildren() do
		const need = get_number(model, "Need")
		if model:GetAttribute("State") ~= "Up" or not need or need <= 0 then
			continue
		end

		const pos = get_position(model)
		if not pos then
			continue
		end

		local name = "Bramble"
		local score = 200

		if model:GetAttribute("Tenacious") == true then
			name = "Tenacious Bramble"
			score = 0
		elseif model:GetAttribute("Writhing") == true then
			name = "Writhing Bramble"
			score = 100
		end

		const left = 1 - math.clamp((get_number(model, "Meter") or 0) / need, 0, 1)
		score += left * 20
		score += math.sqrt(HorizontalDistanceSquared(pos, rosebud))
		score += math.sqrt(HorizontalDistanceSquared(pos, player_pos)) * 0.5

		if model == current then
			score -= CURRENT_BONUS
		end

		if score < best_score then
			const level = get_number(model, "Level")
			best_score = score
			best = {
				Model = model,
				Pos = pos,
				Name = if level then `{name} (lvl {level})` else name,
			}
		end
	end

	return best
end

const function GetLevel(folder: Instance): number
	return get_number(folder, "RosebudLevel") or 1
end

return {
	Find = Find,
	GetLevel = GetLevel,
}
