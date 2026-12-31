const Types = require("@s/types")
const State = require("@s/state")
const StateConfig = require("@s/core/config").State

const StateQuests = require("@s/features/quests").State
const IsMobReady = require("@s/remotes").IsMobReady

const Field = require("@s/movement/field")
const FieldNames = Field.FieldNames
const FieldAvailable = require("@s/features/field_available")

const MOB_TIMEOUT = 60
const MOB_RETRY = 180
const MAX_SPAWNER_DISTANCE = 120

--bosses need their own logic to survive
const BOSS_SPAWNERS: { [string]: boolean? } = {
	["Commando Chick"] = true,
	["King Beetle Cave"] = true,
	CoconutCrab = true,
	StumpSnail = true,
	TunnelBear = true,
}

const spawner_fields: { [Instance]: string | false } = {}
const mob_started: { [string]: number? } = {}
const mob_retries: { [string]: number? } = {}

--- Some mobs like Vicious Bee and Cogmowers don't have a spawner to farm at
const function HasSpawner(monster_type: string?): boolean
	for _, spawner in workspace.MonsterSpawners:GetChildren() do
		const monster = spawner:FindFirstChild("MonsterType")
		if
			not BOSS_SPAWNERS[spawner.Name]
			and monster
			and monster:IsA("StringValue")
			and monster.Value == monster_type
		then
			return true
		end
	end
	return false
end

const function get_spawner_field(spawner: BasePart): string?
	const cached = spawner_fields[spawner]
	if cached ~= nil then
		return cached or nil
	end

	const territory = spawner:FindFirstChild("Territory")
	const zone = if territory and territory:IsA("ObjectValue") then territory.Value else nil

	if zone and FieldNames[zone.Name] then
		spawner_fields[spawner] = zone.Name
		return zone.Name
	end

	const pos = if zone and zone:IsA("BasePart") then zone.Position else spawner.Position
	local nearest: string? = Field.Find(pos)
	local nearest_distance = MAX_SPAWNER_DISTANCE

	if not nearest then
		for _, field in Field.FieldSearch do
			const center = (field.min + field.max) / 2
			const distance = (Vector3.new(center.X, 0, center.Z) - Vector3.new(pos.X, 0, pos.Z)).Magnitude

			if distance < nearest_distance then
				nearest = field.name
				nearest_distance = distance
			end
		end
	end

	spawner_fields[spawner] = nearest or false
	return nearest
end

--- Returns the field and name of a ready spawner, preferring the field we are already in
const function find_spawner(monster_type: string?, current_field: string?): (string?, string?)
	const now = os.clock()
	local best: string?, best_spawner: string?

	for _, spawner in workspace.MonsterSpawners:GetChildren() do
		const name = spawner.Name
		const monster = spawner:FindFirstChild("MonsterType")

		if
			BOSS_SPAWNERS[name]
			or not spawner:IsA("BasePart")
			or not monster
			or not monster:IsA("StringValue")
			or monster.Value ~= monster_type
			or now < (mob_retries[name] or 0)
		then
			continue
		end

		const field = get_spawner_field(spawner)
		if not field or not FieldAvailable(field) or not IsMobReady(name) then
			mob_started[name] = nil
			continue
		end

		if field == current_field then
			return field, name
		elseif not best then
			best, best_spawner = field, name
		end
	end

	return best, best_spawner
end

--- Mobs spawn and get attacked by bees while farming in their field
const function GetField(current_field: string?): (string?, Types.QuestData?)
	for _, first in { true, false } do
		for _, quest in StateQuests.Priority do
			if quest.Type ~= "Mob" or (StateConfig.quest_xmas_prio and quest.Theme == "Xmas") ~= first then
				continue
			end

			const field, spawner = find_spawner(quest.MonsterType, current_field)
			if not field or not spawner then
				continue
			end

			--only count the time spent in the field
			if field == Field.Find(State.Root.Position) then
				const now = os.clock()
				const started = mob_started[spawner] or now
				mob_started[spawner] = started

				if now - started > MOB_TIMEOUT then
					mob_started[spawner] = nil
					mob_retries[spawner] = now + MOB_RETRY
					continue
				end
			end

			return field, quest
		end
	end

	return nil, nil
end

return {
	HasSpawner = HasSpawner,
	GetField = GetField,
}
