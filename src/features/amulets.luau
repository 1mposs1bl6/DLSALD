--- The window where you keep your amulet or take a new one
const Types = require("@s/types")
const Values = require("@s/core/config").Values

const Services = require("@s/services")
const WaitWhile = Services.WaitWhile
const ScreenGui = Services.LocalPlayer.PlayerGui.ScreenGui

const Remotes = require("@s/remotes")
const CogAmulet = require("@s/utils/constants/cog_amulet")
const TIERS, GROUPS = CogAmulet.TIERS, CogAmulet.GROUPS
const ConfigPrefix = CogAmulet.ConfigPrefix

--it ignores clicks at first
const CLICK_DELAY = 0.7
const CONFIRM_TIME = 5

--- `name`: end of the amulet's name without the tier, like "Cog Amulet"
const function GetWindow(name: string): any
	const window: any = ScreenGui:FindFirstChild("RewardsPopUp")
	if not window or not window.Visible then
		return nil
	end

	const frame = window.AmuletFrame
	return if frame.InfoNew.Text ~= "" and string.find(frame.Title.Text, name, 1, true) then window else nil
end

const function HasOld(window: any): boolean
	return window.AmuletFrame.InfoOld.Text ~= "None"
end

--- Returns true if the window was closed
const function KeepOld(window: any): boolean
	task.wait(CLICK_DELAY)

	for _, connection in getconnections(window.NoButton.MouseButton1Click) do
		const fn = connection.Function
		if fn then
			Remotes.SecureCall(fn, Services.ReplicatedStorage.Gui.RewardsPopUp)
		end
	end

	return WaitWhile(function()
		return window.Visible
	end, 2)
end

--- The amulet it offers, nil if it can't be read
const function GetNew(window: any): Types.Amulet?
	for _, connection in getconnections(window.YesButton.MouseButton1Click) do
		const fn = connection.Function
		if not fn then
			continue
		end

		for _, value in debug.getupvalues(fn) do
			if
				type(value) == "table"
				and rawget(value, "Category") == "Amulet"
				and type(rawget(value, "Mods")) == "table"
				and rawget(value, "Type") == window.AmuletFrame.Title.Text
			then
				return value
			end
		end
	end
	return nil
end

const function get_value(amulet: Types.Amulet, buff: Types.AmuletBuff): number?
	for _, mod in amulet.Mods do
		const params = mod.Params
		if
			mod.Type == buff.Type
			and (if params then params.Color else nil) == buff.Color
			and (if params then params.Tag else nil) == buff.Tag
		then
			return if buff.Flat then mod.Value else math.round(mod.Value * 100)
		end
	end
	return nil
end

const function get_capacity(amulet: Types.Amulet): number
	for _, mod in amulet.Mods do
		if mod.Type == "ContainerSpace" then
			return mod.Value
		end
	end
	return 0
end

--- 1 is the worst, 0 if it isn't known
const function get_tier(name: string): number
	for i, tier in TIERS do
		if string.find(name, tier, 1, true) == 1 then
			return i
		end
	end
	return 0
end

const function get_number(id: string, default: number): number
	const value = Values[id]
	return if type(value) == "number" then value else default
end

const function has_group(group: Types.AmuletGroup, tier: number): boolean
	if group.MinTier and tier < group.MinTier then
		return false
	end

	for _, buff in group.Buffs do
		if Values[ConfigPrefix(buff.Name)] == true then
			return true
		end
	end
	return false
end

--- The buff you want from this group, nil if the amulet doesn't have any or it's too low
const function find_wanted(amulet: Types.Amulet, group: Types.AmuletGroup): (Types.AmuletBuff?, number)
	for _, buff in group.Buffs do
		const id = ConfigPrefix(buff.Name)
		const value = if Values[id] == true then get_value(amulet, buff) else nil

		if value and value >= get_number(id .. "_min", buff.Min) then
			return buff, value
		end
	end
	return nil, 0
end

--- Says why it doesn't fit your settings for Cog Amulets, nil if it does
const function GetProblem(amulet: Types.Amulet): string?
	const tier = get_tier(amulet.Type)
	const wanted_tier = Values[CogAmulet.TIER_ID]
	const min_tier = if type(wanted_tier) == "string" then get_tier(wanted_tier) else 1

	if tier < min_tier then
		return `it's below {TIERS[min_tier]}`
	end

	const min_capacity = get_number(CogAmulet.CAPACITY_ID, 0) * 1000
	if get_capacity(amulet) < min_capacity then
		return `its capacity is below {min_capacity}`
	end

	for _, group in GROUPS do
		if has_group(group, tier) and not find_wanted(amulet, group) then
			return `it doesn't have the {group.Name} you want`
		end
	end
	return nil
end

--- How good the buffs you want are, nil if you didn't pick any
const function get_score(amulet: Types.Amulet): number?
	const tier = get_tier(amulet.Type)
	local score, count = 0, 0

	for _, group in GROUPS do
		if has_group(group, tier) then
			const buff, value = find_wanted(amulet, group)
			count += 1
			score += if buff then value / buff.Max else 0
		end
	end

	if get_number(CogAmulet.CAPACITY_ID, 0) > 0 then
		count += 1
		score += get_capacity(amulet) / 250000
	end
	return if count > 0 then score else nil
end

--- Returns if the new Cog Amulet should be equipped, and why
const function Choose(new: Types.Amulet, old: Types.Amulet?): (boolean, string)
	if not old then
		return true, "you didn't have one"
	end

	const new_tier, old_tier = get_tier(new.Type), get_tier(old.Type)
	if new_tier < old_tier then
		return false, "yours has a higher tier"
	end

	const problem = GetProblem(new)
	if problem then
		return false, problem
	elseif new_tier > old_tier then
		return true, "it fits your settings and has a higher tier"
	end

	const new_score, old_score = get_score(new), get_score(old)
	if not new_score or not old_score then
		return false, "it has the same tier, pick the buffs you want to compare them"
	elseif GetProblem(old) then
		return true, "it fits your settings and yours doesn't"
	elseif new_score > old_score + 0.001 then
		return true, "its buffs are better than yours"
	end
	return false, "yours is at least as good"
end

const function is_same(a: Types.Amulet, b: Types.Amulet?): boolean
	if not b or a.Type ~= b.Type or #a.Mods ~= #b.Mods then
		return false
	end

	for i, mod in a.Mods do
		const other = b.Mods[i]
		if mod.Type ~= other.Type or math.abs(mod.Value - other.Value) > 0.0001 then
			return false
		end
	end
	return true
end

const function GetOld(): Types.Amulet?
	const amulets = Remotes.Cache().Amulets
	return if amulets then amulets.Cog else nil
end

--- Equips the new Cog Amulet, this can't be undone. Returns false if the game didn't confirm it
const function Equip(window: any, new: Types.Amulet): boolean
	--what the yes button sends after its question
	Remotes.Event.ClientAcceptAmulet("Cog", new.Type, window.AmuletFrame.InfoNew.Text)
	Remotes.CloseRewards()

	return WaitWhile(function()
		return window.Visible or not is_same(new, GetOld())
	end, CONFIRM_TIME)
end

--- One line with all of its buffs
const function Describe(window: any): string
	const frame = window.AmuletFrame
	return `{frame.Title.Text} ({string.gsub(string.gsub(frame.InfoNew.Text, "^%s+", ""), "%s*\n%s*", ", ")})`
end

return {
	GetWindow = GetWindow,
	HasOld = HasOld,
	KeepOld = KeepOld,

	GetNew = GetNew,
	GetOld = GetOld,
	GetProblem = GetProblem,
	Choose = Choose,
	Equip = Equip,
	Describe = Describe,
}
