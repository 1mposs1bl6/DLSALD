const Manager = require("@s/core/manager")
const Quests = require("@s/features/quests")

const State = require("@s/state")
const Context = State.Context

const Services = require("@s/services")
const Player = Services.LocalPlayer

const MemoryMatch = require("@s/features/memory_match")
const MinigameLayer = Player.PlayerGui.ScreenGui.MinigameLayer

const Dialog = Player.PlayerGui.ScreenGui.NPC
const DialogFeature = require("@s/features/dialog")
const DoDialog = DialogFeature.Run
const StickBug = require("@s/features/stickbug")
const RBC = require("@s/features/rbc")
const Cache = require("@s/remotes").Cache

const STALL_COOLDOWN = 15
local next_dialog, next_match = 0, 0

Manager.Add("menus", function(context)
	--[[ const pos = State.Root.Position
	if
		min
		and max
		and pos.X >= min.X
		and pos.X <= max.X
		and pos.Y >= min.Y
		and pos.Y <= max.Y
		and pos.Z >= min.Z
		and pos.Z <= max.Z
		and antchallenge(context, min, max)
	then
		return true
	end ]]

	if Dialog.Visible then
		if os.clock() >= next_dialog then
			Quests.Reset()

			--the player can also open this, or another task stopped us while talking to him
			const npc = DialogFeature.GetNpcName()
			const stickbug = if npc == "Stick Bug" then StickBug.GetOpenOption() else nil
			const rbc = if npc == "Robo Bear" then RBC.GetOpenOption(Cache()) else nil
			if stickbug then
				StickBug.Challenge.Own = true
			end

			const ok, picked = DoDialog(stickbug or rbc)
			if stickbug and not picked then
				StickBug.Challenge.Own = false
			elseif rbc and picked then
				RBC.State.PickedTime = os.clock()
			end

			if Context.Cancelled then
				return false
			end

			task.wait(0.25)
			if not ok then
				next_dialog = os.clock() + STALL_COOLDOWN
			end
		end
	else
		next_dialog = 0
	end

	if MinigameLayer.Visible then
		local has_match = false

		for _, match_game in MinigameLayer:GetChildren() do
			if not match_game:IsA("ImageLabel") then
				continue
			end

			const grids = match_game:FindFirstChild("GuiGrid")
			const chances = match_game:FindFirstChild("ChancesFrame")
			const chances_label = if chances then chances:FindFirstChild("CountLabel") else nil

			if
				grids
				and chances_label
				and match_game.Position.Y.Scale ~= 1
				and chances_label:IsA("TextLabel")
				and chances_label.Text ~= "0"
			then
				for _, grid in grids:GetChildren() do
					if grid:FindFirstChild("MemoryMatchGuiSlot") then
						has_match = true

						if os.clock() >= next_match then
							const ok = MemoryMatch()

							if not ok then
								if not Context.Cancelled then
									next_match = os.clock() + STALL_COOLDOWN
								end
								break
							end

							--in case there are other menus after like quests
							return false
						end
					end
				end
			end
		end

		if not has_match then
			next_match = 0
		end
	else
		next_match = 0
	end

	return true
end)

Manager.EnabledTasks.menus = true
return nil
