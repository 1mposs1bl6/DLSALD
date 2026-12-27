const StateConfig = require("@s/core/config").State
const Items = require("@s/listeners/state").Items
const IsMobReady = require("@s/remotes").IsMobReady

const Field = require("@s/movement/field")
const FieldNames = Field.FieldNames

--- False while a boss is in the field
const function IsSafe(field: string): boolean
	return not (
		field == "Stump Field" and IsMobReady("StumpSnail")
		or field == "Coconut Field" and IsMobReady("CoconutCrab")
		or field == "Mountain Top Field" and Items.Mondo ~= nil
	)
end

const function GetColor(field: string): string?
	return if table.find(Field.ListBlue(), field)
		then "Blue"
		elseif table.find(Field.ListRed(), field) then "Red"
		elseif table.find(Field.ListWhite(), field) then "White"
		else nil
end

--- `selected`: the field picked by the player, used if it's available
const function GetByColor(color: string, selected: string?): string?
	const fields = if color == "Blue"
		then Field.ListBlue()
		elseif color == "Red" then Field.ListRed()
		elseif color == "White" then Field.ListWhite()
		else nil

	if not fields then
		return nil
	end

	if selected and FieldNames[selected] and IsSafe(selected) then
		return selected
	elseif table.find(fields, StateConfig.field) and IsSafe(StateConfig.field) then
		return StateConfig.field
	end

	--sorted by bee requirement so the last ones are the best
	for i = #fields, 1, -1 do
		if IsSafe(fields[i]) then
			return fields[i]
		end
	end
	return nil
end

return {
	IsSafe = IsSafe,
	GetColor = GetColor,
	GetByColor = GetByColor,
}
