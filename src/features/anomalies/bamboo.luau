const State = require("@s/state")
const Context = State.Context

const WaitWhile = require("@s/services").WaitWhile

const Walk = require("@s/movement/walk")
const HorizontalDistanceSquared = Walk.HorizontalDistanceSquared

const CURRENT_BONUS = 15

--grown shoots are springs which launch us 40 studs up, a normal jump reaches the lowest one
const SPRING_HEIGHT = 36
const GROUND_JUMP = 14
const JUMP_DISTANCE = 45

const MAX_ATTEMPTS = 6
const MAX_JUMPS = 20
const JUMP_TIME = 4
const UNLOCK_TIME = 3

export type BambooShoot = {
	read Model: Instance,
	--- Top of the platform
	read Pos: Vector3,
	read Radius: number,
	--- Part of the pollen it still needs
	read Left: number,
	--- The tall one in the middle doesn't need any pollen
	read NeedsPollen: boolean,
	read Grown: boolean,
	read Solid: boolean,
}

const function List(folder: Instance): { BambooShoot }
	const list: { BambooShoot } = {}

	for _, model in folder:GetChildren() do
		const platform = model:FindFirstChild("Platform")
		if not platform or not platform:IsA("BasePart") then
			continue
		end

		const need = model:GetAttribute("Need")
		const meter = model:GetAttribute("Meter")
		const solid = model:GetAttribute("Solid") == true

		const growing = type(need) == "number" and need > 0
		const left = if type(need) == "number" and growing
			then 1 - math.clamp((if type(meter) == "number" then meter else 0) / need, 0, 1)
			else 0

		--it's a cylinder on its side
		const pos, size = platform.Position, platform.Size
		table.insert(list, {
			Model = model,
			Pos = Vector3.new(pos.X, pos.Y + size.X / 2, pos.Z),
			Radius = size.Y / 2,
			Left = left,
			NeedsPollen = growing,
			Grown = solid or model:GetAttribute("Locked") == true or left <= 0,
			Solid = solid,
		})
	end

	return list
end

--- Finds the shoot to collect pollen at, nil if all of them are grown
const function Find(folder: Instance, current: Instance?): BambooShoot?
	const player_pos = State.Root.Position
	local best: BambooShoot?
	local best_score = math.huge

	for _, shoot in List(folder) do
		if shoot.Grown then
			continue
		end

		local score = shoot.Left * 40 + math.sqrt(HorizontalDistanceSquared(shoot.Pos, player_pos)) * 0.5
		if shoot.Model == current then
			score -= CURRENT_BONUS
		end

		if score < best_score then
			best = shoot
			best_score = score
		end
	end

	return best
end

const function CountGrown(folder: Instance): number
	local count = 0
	for _, shoot in List(folder) do
		if shoot.Grown and shoot.NeedsPollen then
			count += 1
		end
	end
	return count
end

--- The item above the shoots, gone after we got it. The game draws it only for us
const function GetItem(): (Vector3?, boolean)
	const particles = workspace:FindFirstChild("Particles") or workspace
	const item = particles:FindFirstChild("BambooMinigameToken")
	if not item or not item:IsA("BasePart") then
		return nil, false
	end

	const lock = particles:FindFirstChild("BambooMinigameLock")
	const gui = if lock then lock:FindFirstChildOfClass("BillboardGui") else nil
	return item.Position, gui ~= nil and gui.Size.X.Scale > 0.1
end

const function get_standing(shoots: { BambooShoot }): BambooShoot?
	const pos = State.Root.Position
	for _, shoot in shoots do
		const height = pos.Y - shoot.Pos.Y
		const radius = shoot.Radius + 1.5

		if
			shoot.Solid
			and height > 0.5
			and height < 7
			and HorizontalDistanceSquared(pos, shoot.Pos) <= radius * radius
		then
			return shoot
		end
	end
	return nil
end

--- The lowest shoot which can be reached with one jump and wasn't visited yet, some have their own item
const function get_next(
	shoots: { BambooShoot },
	from: Vector3,
	reach: number,
	visited: { [Instance]: boolean? }
): BambooShoot?
	local best: BambooShoot?
	for _, shoot in shoots do
		const height = shoot.Pos.Y - from.Y

		if
			shoot.Solid
			and not visited[shoot.Model]
			and height > -reach
			and height <= reach
			and HorizontalDistanceSquared(shoot.Pos, from) <= JUMP_DISTANCE * JUMP_DISTANCE
			and (not best or shoot.Pos.Y < best.Pos.Y)
		then
			best = shoot
		end
	end
	return best
end

--- The lowest shoot which is higher than `from`
const function get_higher(shoots: { BambooShoot }, from: Vector3, reach: number): BambooShoot?
	local best: BambooShoot?
	for _, shoot in shoots do
		const height = shoot.Pos.Y - from.Y

		if
			shoot.Solid
			and height > 1
			and height <= reach
			and HorizontalDistanceSquared(shoot.Pos, from) <= JUMP_DISTANCE * JUMP_DISTANCE
			and (not best or shoot.Pos.Y < best.Pos.Y)
		then
			best = shoot
		end
	end
	return best
end

const function jump_to(goal: Vector3): boolean
	return Walk.JumpTo(function()
		return goal
	end, JUMP_TIME)
end

--- Jumps up the grown shoots to the item at the top. Returns false if it couldn't get it
const function Climb(folder: Instance): boolean
	const humanoid, root = State.Humanoid, State.Root
	const visited: { [Instance]: boolean? } = {}

	for _ = 1, MAX_ATTEMPTS do
		if not Walk.WaitUntilLanded(State.Character, humanoid) then
			return false
		end

		if not get_standing(List(folder)) then
			const feet = root.Position - Vector3.new(0, 3, 0)
			local first: BambooShoot?

			for _, shoot in List(folder) do
				if
					shoot.Solid
					and shoot.Pos.Y - feet.Y <= GROUND_JUMP
					and (not first or shoot.Pos.Y < first.Pos.Y)
				then
					first = shoot
				end
			end

			if not first then
				return false
			end

			Walk.WalkTo(humanoid, root, first.Pos, first.Radius + 4)
			if not jump_to(first.Pos) then
				return false
			end
		end

		for _ = 1, MAX_JUMPS do
			const item, locked = GetItem()
			if not item then
				return true
			end

			const shoots = List(folder)
			const standing = get_standing(shoots)
			if Context.Cancelled or not folder.Parent then
				return false
			elseif not standing then
				break
			end

			visited[standing.Model] = true
			const in_reach = item.Y - standing.Pos.Y <= SPRING_HEIGHT + 3
				and HorizontalDistanceSquared(item, standing.Pos) <= JUMP_DISTANCE * JUMP_DISTANCE
			local next_shoot = get_next(shoots, standing.Pos, SPRING_HEIGHT, visited)
			if not next_shoot and not in_reach then
				next_shoot = get_higher(shoots, standing.Pos, SPRING_HEIGHT)
			end

			if in_reach and not locked and not next_shoot then
				if not jump_to(item) then
					return false
				end
			elseif next_shoot then
				visited[next_shoot.Model] = true
				if not jump_to(next_shoot.Pos) then
					return false
				end
			elseif not in_reach then
				return false
			elseif
				WaitWhile(function()
					const _, still_locked = GetItem()
					return not Context.Cancelled and still_locked
				end, UNLOCK_TIME) == false
			then
				--we're at the top and it's still locked
				return false
			end
		end
	end

	return GetItem() == nil
end

return {
	List = List,
	Find = Find,
	CountGrown = CountGrown,
	GetItem = GetItem,
	Climb = Climb,
}
