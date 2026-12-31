const Tasks = require("@s/core/tasks")
const GetUpdateEvent = require("@s/core/config").GetUpdateEvent

const GetMobCooldown = require("@s/remotes").GetMobCooldown
const FormatTime = require("@s/utils/format").FormatTime

--- `Spawner`: name in workspace.MonsterSpawners
const BOSSES = {
	{ Name = "Commando Chick", Spawner = "Commando Chick", Update = GetUpdateEvent("boss_timer_commando") },
	{ Name = "Coconut Crab", Spawner = "CoconutCrab", Update = GetUpdateEvent("boss_timer_crab") },
	{ Name = "Tunnel Bear", Spawner = "TunnelBear", Update = GetUpdateEvent("boss_timer_tunnel_bear") },
	{ Name = "King Beetle", Spawner = "King Beetle Cave", Update = GetUpdateEvent("boss_timer_king_beetle") },
	{ Name = "Stump Snail", Spawner = "StumpSnail", Update = GetUpdateEvent("boss_timer_snail") },
}

Tasks.Add("boss_timers", function()
	while true do
		for _, boss in BOSSES do
			const left = GetMobCooldown(boss.Spawner)
			const text = if not left then "Unknown" elseif left > 0 then FormatTime(left) else "Ready"
			boss.Update(`{boss.Name}: {text}`)
		end

		task.wait(1)
	end
end)
return nil
