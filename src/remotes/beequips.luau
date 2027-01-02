const Types = require("@s/types")
const SecureCall = require("@s/remotes/secure_call")
const ReplicatedStorage = game:GetService("ReplicatedStorage")

const FileModule = ReplicatedStorage.Beequips.BeequipFile
const BeequipFile = require(FileModule) :: any
const Inspector = require(ReplicatedStorage.Gui.BeequipMenus.BeequipInspector) :: any
const StatsBox = ReplicatedStorage.Gui.BeequipMenus.BeequipStatsBox

const BeeStatMods = require(ReplicatedStorage.BeeStats.BeeStatMods) :: any
const StatModifiers = require(ReplicatedStorage.StatModifiers) :: any

const Tools: Types.BeequipTools = {
	MAX_WAXES = BeequipFile.MAX_WAXES,
	InspectorSetFile = Inspector.SetBeequipFile,

	Clone = function(file: any)
		return SecureCall(BeequipFile.Clone, FileModule, file)
	end,

	GetModifiers = function(file: any)
		return SecureCall(BeequipFile.GenerateModifiers, FileModule, file)
	end,

	--- Worded like the game does, as if the beequip only had this
	Describe = function(mod, value)
		const copy = table.clone(mod) :: any
		if not mod.Stat then
			copy.Value = value
			return (SecureCall(StatModifiers.Description, StatsBox, copy))
		end

		const stat = SecureCall(BeeStatMods.GetType, StatsBox, mod.Stat)
		copy.Value = if stat.Op == "Mul" then value + 1 else value
		return (SecureCall(stat.Desc, StatsBox, copy))
	end,
}

return Tools
