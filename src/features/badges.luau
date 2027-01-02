--- Badges of fields, and collecting the ones which are done
const Types = require("@s/types")
const State = require("@s/state")
const StateConfig = require("@s/core/config").State
const Remotes = require("@s/remotes")
const FieldNames = require("@s/movement/field").FieldNames

const COLLECT_DELAY = 1.5

export type FieldBadge = {
	read Field: string,
	read Level: number,
	read Needed: number,
}

const Badges = Remotes.Badges
local fields: { [string]: string }?

--- Names of the badges by their field
const function get_fields(): { [string]: string }
	if fields then
		return fields
	end

	const new: { [string]: string } = {}
	for name, set in Badges.GetSets() do
		const zone = set.Task.Zone
		if zone then
			new[zone] = name
		end
	end
	fields = new
	return new
end

--- Nil if the badge has its highest level, or has to be collected first
const function GetFieldBadge(field: string, data: Types.ClientStatCache): FieldBadge?
	const name = get_fields()[field]
	const badge = if name then Badges.GetSetData(name, data) else nil
	if not badge or not badge.NextTier or badge.Collectible then
		return nil
	end

	return {
		Field = field,
		Level = badge.LastTier or 0,
		Needed = (badge.GoalAmount or 0) - (badge.CurrentAmount or 0),
	}
end

--- The field whose badge should be farmed next
const function GetBest(data: Types.ClientStatCache, can_farm: (string) -> boolean): FieldBadge?
	const priority = StateConfig.badges_prio
	local best: FieldBadge?
	local best_level = 0

	for field in FieldNames do
		const badge = if can_farm(field) then GetFieldBadge(field, data) else nil
		if not badge then
			continue
		end

		-- stylua: ignore
		const level = if priority == "Highest Level" then -badge.Level
			elseif priority == "Lowest Level" then badge.Level
			else 0

		if not best or level < best_level or level == best_level and badge.Needed < best.Needed then
			best = badge
			best_level = level
		end
	end
	return best
end

--- Collects every badge which is done, not only the ones of fields
const function CollectAll()
	for name in Badges.GetSets() do
		const badge = Badges.GetSetData(name, Remotes.Cache())
		if badge and badge.Collectible then
			const console = assert(State.Console)
			console.Log(`Claiming the {name} Badge (level {badge.NextTier})`);

			(Remotes.Event :: any).BadgeEvent("Collect", name)
			task.wait(COLLECT_DELAY)
		end
	end
end

return {
	GetFieldBadge = GetFieldBadge,
	GetBest = GetBest,
	CollectAll = CollectAll,
}
