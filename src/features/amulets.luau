--- The window where you keep your amulet or take a new one
const Types = require("@s/types")
const Values = require("@s/core/config").Values

const Services = require("@s/services")
const WaitWhile = Services.WaitWhile
const ScreenGui = Services.LocalPlayer.PlayerGui.ScreenGui

const Remotes = require("@s/remotes")
const Constants = require("@s/utils/constants/amulets")
const BuffID, CountID = Constants.BuffID, Constants.CountID
const BaseID, TierID = Constants.BaseID, Constants.TierID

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

--- The amulet which waits for an answer, if there is one
const function GetOffer(): (Types.AmuletKind?, any)
	for _, kind in Constants.List do
		const window = GetWindow(kind.Title)
		if window then
			return kind, window
		end
	end
	return nil, nil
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

--- In percent unless it's a flat number, 0 if it doesn't have it
const function get_value(amulet: Types.Amulet, buff: Types.AmuletBuff | Types.AmuletBase, flat: boolean?): number
	const wanted: any = buff

	for _, mod in amulet.Mods do
		const params: any = mod.Params or {}
		if
			mod.Type == wanted.Type
			and params.Color == wanted.Color
			and params.Tag == wanted.Tag
			and params.Zone == wanted.Zone
			and params.Ability == wanted.Ability
		then
			if flat then
				return mod.Value
			end
			--"x1.25" is as much as "+25%"
			return math.round((if mod.Op == "Mul" then mod.Value - 1 else mod.Value) * 100)
		end
	end
	return 0
end

--- 1 is the worst and for amulets without tiers, 0 if it isn't known
const function get_tier(kind: Types.AmuletKind, name: string): number
	if not kind.Tiers then
		return 1
	end

	for i, tier in kind.Tiers do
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

--- How many buffs from this group you want, 0 if you didn't pick any or this tier can't have them
const function get_wanted_count(kind: Types.AmuletKind, group: Types.AmuletGroup, tier: number): number
	local picked = 0
	for _, buff in group.Buffs do
		if Values[BuffID(kind, buff.Name)] == true then
			picked += 1
		end
	end
	return math.min(picked, group.Count[tier] or 0, get_number(CountID(kind, group), 1))
end

--- How good the buffs you want from this group are, from best to worst. Leaves out those which are too low
const function get_wanted(kind: Types.AmuletKind, amulet: Types.Amulet, group: Types.AmuletGroup): { number }
	const found: { number } = {}

	for _, buff in group.Buffs do
		const id = BuffID(kind, buff.Name)
		const value = if Values[id] == true then get_value(amulet, buff, buff.Flat) else 0

		if value > 0 and value >= get_number(id .. "_min", buff.Min) then
			table.insert(found, value / buff.Max)
		end
	end

	table.sort(found, function(a, b)
		return a > b
	end)
	return found
end

const function get_base(amulet: Types.Amulet, base: Types.AmuletBase): number
	const value = get_value(amulet, base, base.Thousands)
	return if base.Thousands then value / 1000 else value
end

--- Says why it doesn't fit your settings, nil if it does
const function GetProblem(kind: Types.AmuletKind, amulet: Types.Amulet): string?
	const tier = get_tier(kind, amulet.Type)
	const tiers = kind.Tiers

	if tiers then
		const wanted_tier = Values[TierID(kind)]
		const min_tier = if type(wanted_tier) == "string" then get_tier(kind, wanted_tier) else 1
		if tier < min_tier then
			return `it's below {tiers[min_tier]}`
		end
	end

	for _, base in kind.Bases do
		const min = get_number(BaseID(kind, base), 0)
		if get_base(amulet, base) < min then
			return `its {string.lower(base.Name)} is below {min}{if base.Thousands then "k" else "%"}`
		end
	end

	for _, group in kind.Groups do
		const count = get_wanted_count(kind, group, tier)
		if count > 0 and #get_wanted(kind, amulet, group) < count then
			return `it doesn't have the {group.Name} you want`
		end
	end
	return nil
end

--- How good the buffs you want are, nil if you didn't pick any
const function get_score(kind: Types.AmuletKind, amulet: Types.Amulet): number?
	const tier = get_tier(kind, amulet.Type)
	local score, count = 0, 0

	for _, group in kind.Groups do
		const wanted = get_wanted_count(kind, group, tier)
		if wanted > 0 then
			count += 1

			--more than you need is better too
			for _, value in get_wanted(kind, amulet, group) do
				score += value
			end
		end
	end

	for _, base in kind.Bases do
		if get_number(BaseID(kind, base), 0) > 0 then
			count += 1
			score += get_base(amulet, base) / base.Max
		end
	end
	return if count > 0 then score else nil
end

--- Returns if the new amulet should be equipped, and why
const function Choose(kind: Types.AmuletKind, new: Types.Amulet, old: Types.Amulet?): (boolean, string)
	if not old then
		return true, "you didn't have one"
	end

	const new_tier, old_tier = get_tier(kind, new.Type), get_tier(kind, old.Type)
	if new_tier < old_tier then
		return false, "yours has a higher tier"
	end

	const problem = GetProblem(kind, new)
	if problem then
		return false, problem
	elseif new_tier > old_tier then
		return true, "it fits your settings and has a higher tier"
	end

	const new_score, old_score = get_score(kind, new), get_score(kind, old)
	if not new_score or not old_score then
		return false, "pick the buffs you want in Configure Amulet to compare them"
	elseif GetProblem(kind, old) then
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

const function GetOld(kind: Types.AmuletKind): Types.Amulet?
	const amulets = Remotes.Cache().Amulets
	return if amulets then amulets[kind.Group] else nil
end

--- Equips the new amulet, this can't be undone. Returns false if the game didn't confirm it
const function Equip(kind: Types.AmuletKind, window: any, new: Types.Amulet): boolean
	--what the yes button sends after its question
	Remotes.Event.ClientAcceptAmulet(kind.Group, new.Type, window.AmuletFrame.InfoNew.Text)
	Remotes.CloseRewards()

	return WaitWhile(function()
		return window.Visible or not is_same(new, GetOld(kind))
	end, CONFIRM_TIME)
end

--- One line with all of its buffs
const function Describe(window: any): string
	const frame = window.AmuletFrame
	return `{frame.Title.Text} ({string.gsub(string.gsub(frame.InfoNew.Text, "^%s+", ""), "%s*\n%s*", ", ")})`
end

return {
	GetWindow = GetWindow,
	GetOffer = GetOffer,
	HasOld = HasOld,
	KeepOld = KeepOld,

	GetNew = GetNew,
	GetOld = GetOld,
	GetProblem = GetProblem,
	Choose = Choose,
	Equip = Equip,
	Describe = Describe,
}
