const State = require("@s/state")
const StateConfig = require("@s/core/config").State

const Manager = require("@s/core/manager")
const EnabledTasks = Manager.EnabledTasks

const Quests = require("@s/features/quests")
const StateQuests = Quests.State
const FieldAvailable = require("@s/features/field_available")

const IGNORE_TIME = 1800
const MAX_DEATHS = 3

export type AnomalyName = "Brambles" | "Beams" | "Bamboo"

export type Anomaly = {
	read Name: AnomalyName,
	read Title: string,
	read Field: string,
	read Folder: Instance,
}

--the game only has one kind of anomaly per field
const LIST: {
	{
		read Name: AnomalyName,
		read Title: string,
		read Field: string,
		read Folder: string,
		read Setting: string,
	}
} =
	{
		{
			Name = "Brambles",
			Title = "Brambles",
			Field = "Rose Field",
			Folder = "BrambleAnomaly",
			Setting = "anomaly_brambles",
		},
		{
			Name = "Beams",
			Title = "Sunflower Beams",
			Field = "Sunflower Field",
			Folder = "SunflowerBeamsAnomaly",
			Setting = "anomaly_beams",
		},
		{
			Name = "Bamboo",
			Title = "Bamboo Shoots",
			Field = "Bamboo Field",
			Folder = "BambooMinigame",
			Setting = "anomaly_bamboo",
		},
	}

const Fields: { [AnomalyName]: string } = {}
for _, info in LIST do
	Fields[info.Name] = info.Field
end

--anomalies which got stuck or defeated us too often, until when to stay away from them
const ignored: { [Instance]: number? } = {}
const deaths: { [Instance]: number? } = {}

--- The folder is only there while the anomaly is running
const function get_folder(name: string): Instance?
	const happenings = workspace:FindFirstChild("Happenings")
	return if happenings then happenings:FindFirstChild(name) else nil
end

const function clean_up()
	for _, list in { ignored, deaths } do
		for folder in list do
			if not folder.Parent then
				list[folder] = nil
			end
		end
	end
end

const function by_setting(setting: string): boolean
	return StateConfig.anomalies and (StateConfig :: any)[setting] == true
end

const function by_quest(name: AnomalyName): boolean
	return StateConfig.quest_anomalies and StateQuests.Anomalies[name] == true
end

const function IsWanted(name: AnomalyName): boolean
	for _, info in LIST do
		if info.Name == name then
			return by_setting(info.Setting) or by_quest(name)
		end
	end
	return false
end

--- If any anomaly could be played with the current settings
const function IsEnabled(): boolean
	return StateConfig.anomalies or StateConfig.quest_anomalies and Quests.IsEnabled()
end

const function IsRunning(field: string): boolean
	for _, info in LIST do
		if info.Field == field then
			return get_folder(info.Folder) ~= nil
		end
	end
	return false
end

--- Returns the running anomaly to play, the one in the current field first
const function Find(): Anomaly?
	local best: Anomaly?
	clean_up()

	for _, info in LIST do
		const folder = get_folder(info.Folder)

		if
			not folder
			or #folder:GetChildren() == 0
			or os.clock() < (ignored[folder] or 0)
			or not (by_setting(info.Setting) or by_quest(info.Name))
			or not FieldAvailable(info.Field)
		then
			continue
		end

		if not best or info.Field == State.FieldName then
			best = {
				Name = info.Name,
				Title = info.Title,
				Field = info.Field,
				Folder = folder,
			}
		end
	end

	return best
end

--- Fields of the anomalies which are switched on in Combat
const function GetFields(): { [string]: boolean? }
	const fields: { [string]: boolean? } = {}
	for _, info in LIST do
		if by_setting(info.Setting) then
			fields[info.Field] = true
		end
	end
	return fields
end

const function Ignore(folder: Instance)
	ignored[folder] = os.clock() + IGNORE_TIME
end

--- Returns true if it's time to give up on this anomaly
const function Died(folder: Instance): boolean
	const count = (deaths[folder] or 0) + 1
	deaths[folder] = count

	if count >= MAX_DEATHS then
		Ignore(folder)
		return true
	end
	return false
end

--- Stops less important tasks if there's an anomaly to play right now
const function Refresh()
	EnabledTasks.anomalies = IsEnabled() or nil
	if EnabledTasks.anomalies and Find() then
		Manager.CancelTask1("anomalies")
	end
end

return {
	Fields = Fields,

	IsWanted = IsWanted,
	IsEnabled = IsEnabled,
	IsRunning = IsRunning,

	Find = Find,
	GetFields = GetFields,
	Ignore = Ignore,
	Died = Died,
	Refresh = Refresh,
}
