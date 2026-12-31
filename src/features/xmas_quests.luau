const Types = require("@s/types")
const StateConfig = require("@s/core/config").State
const QuestData = require("@s/remotes").QuestData

--his quests can only be done in order and he gets more of them during the event, so they're one choice
const BEE_BEAR = "Bee Bear's Quests"

--- Beesmas quests have the year in their name, like OnettXmas26 and BeeBear26_1
const function get_year(quest: Types.Quest): number?
	if quest.Theme ~= "Xmas" then
		return nil
	end
	return tonumber(string.match(quest.Name, "Xmas(%d%d)$") or string.match(quest.Name, "^BeeBear(%d%d)_"))
end

const function get_label(quest: Types.Quest): string
	if quest.NPC and string.find(quest.NPC, "Bee Bear", 1, true) then
		return BEE_BEAR
	end

	const title = quest.DisplayName
	return if type(title) == "string" then title else quest.Name
end

--- Every quest of the newest Beesmas
const function List(): { [string]: boolean? }
	const list: { [string]: boolean? } = {}
	local newest = 0

	for _, quest in QuestData do
		newest = math.max(newest, get_year(quest) or 0)
	end

	for _, quest in QuestData do
		if get_year(quest) == newest and not quest.Hidden then
			list[get_label(quest)] = true
		end
	end

	return list
end

--- Always true for quests which aren't from Beesmas, or if the player didn't pick any
const function IsPicked(quest: Types.Quest): boolean
	const picked = StateConfig.quest_xmas_pick
	return quest.Theme ~= "Xmas" or next(picked) == nil or picked[get_label(quest)] == true
end

return {
	List = List,
	IsPicked = IsPicked,
}
