const Types = require("@s/types")
const StateConfig = require("@s/core/config").State

const State = require("@s/state")
const Context = State.Context

const Remotes = require("@s/remotes")
const WaitWhile = require("@s/services").WaitWhile
const FormatNum = require("@s/utils/format").FormatNum

--too rare to give away for a quest
const KEPT_ITEMS: { [string]: boolean? } = {
	Gold = true,
	Diamond = true,
	Mythic = true,
	Star = true,
	Ticket = true,
	StarTreat = true,
	RuneShard = true,
	RuneShards = true,
}

--- What a quest wants us to donate
local quest_offer: { Item: string, Amount: number }?

const function normalize(name: string): string
	return (string.gsub(string.lower(name), "%s", ""))
end

const function FindItem(): (Types.EggTypeName?, string?)
	const wanted = normalize(StateConfig.windshrine_item)

	for name, item in Remotes.EggTypes do
		if
			item.DonatableToWindShrine
			and (
				normalize(name) == wanted
				or normalize(item.DisplayName) == wanted
				or normalize(item.PluralDisplayName) == wanted
			)
		then
			return name, item.DisplayName
		end
	end

	return nil, nil
end

const function time_left(data: Types.ClientStatCache): number
	const last = data.SystemTimes.WindShrine
	return if last then math.max(3600 - (workspace:GetServerTimeNow() - last), 0) else 0
end

--- What to donate next. Cloud Vials go first once there are enough of them
const function get_offer(data: Types.ClientStatCache): (string?, string?, number)
	if quest_offer then
		const egg = Remotes.EggTypes[quest_offer.Item :: Types.EggTypeName]
		return quest_offer.Item, egg.DisplayName, quest_offer.Amount
	end

	if StateConfig.vials_donate then
		const amount = math.floor(StateConfig.vials_min)
		if (data.Eggs.CloudVial or 0) >= amount then
			return "CloudVial", "Cloud Vial", amount
		end
	end

	if StateConfig.windshrine then
		const item, display_name = FindItem()
		const amount = math.floor(StateConfig.windshrine_amount)

		if item and amount >= 1 and (data.Eggs[item] or 0) >= amount then
			return item, display_name, amount
		end
	end

	return nil, nil, 0
end

const function GetCooldown(data: Types.ClientStatCache): number
	const remaining = time_left(data)
	if remaining > 0 then
		return remaining
	end
	return if get_offer(data) then 0 else 30
end

const function Donate(): boolean
	const item, display_name, amount = get_offer(Remotes.Cache())
	if not item then
		return false
	end

	const console = assert(State.Console)
	console.Status(nil, `Donating {amount}x {display_name} to Wind Shrine`)

	Remotes.Event.WindShrineDonation(item, amount)
	Remotes.Event.WindShrineTrigger()

	return WaitWhile(function()
		return not Context.Cancelled and time_left(Remotes.Cache()) <= 0
	end, 4) and not Context.Cancelled
end

const function CanQuestDonate(item: string): boolean
	const egg = Remotes.EggTypes[item :: Types.EggTypeName]
	return egg ~= nil and egg.DonatableToWindShrine == true and not KEPT_ITEMS[item]
end

--- Returns false if you don't have enough of it
const function SetQuestOffer(item: string?, amount: number): boolean
	quest_offer = nil

	if
		item
		and amount >= 1
		and CanQuestDonate(item)
		and (Remotes.Cache().Eggs[item :: Types.EggTypeName] or 0) >= amount
	then
		quest_offer = { Item = item, Amount = amount }
		return true
	end
	return false
end

const function CheckFavour()
	const shrine = Remotes.Cache().WindShrine
	const notify = assert(State.Notify)
	notify("Wind Shrine", `Favour: {FormatNum(if shrine then shrine.WindyFavor or 0 else 0)}`)
end

return {
	FindItem = FindItem,
	GetCooldown = GetCooldown,
	Donate = Donate,
	CanQuestDonate = CanQuestDonate,
	SetQuestOffer = SetQuestOffer,
	CheckFavour = CheckFavour,
}
