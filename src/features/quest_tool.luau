const Types = require("@s/types")
const State = require("@s/state")
const StateConfig = require("@s/core/config").State

const Remotes = require("@s/remotes")
const Equipment = require("@s/features/equipment")
const FieldAvailable = require("@s/features/field_available")
const StateQuests = require("@s/features/quests").State

--- The tool you had before a quest needed another one
local old_tool: string?
local warned: string?

const function is_equipped(tool: string): boolean
	return State.Character:FindFirstChild(tool) ~= nil
end

const function get_equipped(): string?
	for _, tool in Remotes.Cache().Collectors do
		if is_equipped(tool) then
			return tool
		end
	end
	return nil
end

--- If we can go back to the tool which is equipped now
const function can_return(title: string): boolean
	if old_tool then
		return true
	end

	const current = get_equipped()
	if current and Equipment.CanEquip(current) then
		return true
	end

	if warned ~= title then
		warned = title
		const console = assert(State.Console)
		console.Warn(`Not changing your tool for {title}, Atlas doesn't know where to equip your {current or "tool"} again`)
	end
	return false
end

--- A quest for pollen with one tool. It's the same in every field, so this is for when no other quest needs one
const function GetField(): (string?, Types.QuestData?)
	const field = StateConfig.field
	if not StateConfig.quest_tools or not FieldAvailable(field) then
		return nil, nil
	end

	for _, quest in StateQuests.Priority do
		const tool = quest.Tool
		if
			quest.Type == "Tool"
			and tool
			and (is_equipped(tool) or Equipment.CanEquip(tool) and can_return(quest.Title))
		then
			return field, quest
		end
	end
	return nil, nil
end

--- Returns false if it was cancelled or couldn't be equipped
const function Use(tool: string): boolean
	if is_equipped(tool) then
		return true
	end

	const current = get_equipped()
	if not Equipment.Equip(tool) then
		return false
	end

	if not is_equipped(tool) then
		return false
	end
	old_tool = old_tool or current
	return true
end

--- Equips the tool from before the quest. Returns false if it was cancelled
const function Restore(): boolean
	const tool = old_tool
	if not tool then
		return true
	end

	if not is_equipped(tool) and not Equipment.Equip(tool) then
		return false
	end

	if is_equipped(tool) then
		old_tool = nil
	end
	return true
end

return {
	GetField = GetField,
	Use = Use,
	Restore = Restore,
	IsChanged = function(): boolean
		return old_tool ~= nil
	end,
}
