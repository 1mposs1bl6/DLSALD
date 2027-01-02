--- Buying drives with the Cogs of a challenge, they're gone when it ends
const Types = require("@s/types")
const StateConfig = require("@s/core/config").State
const State = require("@s/state")
const Player = require("@s/services").LocalPlayer
const Remotes = require("@s/remotes")

export type Drive = {
	read Name: string,
	read Honey: number,
}

--the other ones are needed for a Glitched Drive, so they're bought later
const DRIVES = { "Glitched", "Red", "Blue", "White" }

const function can_pay(cost: { Types.BundleCost }, data: Types.ClientStatCache): boolean
	for _, v in cost do
		const have = if v.Category == "Honey"
			then Player.CoreStats.Honey.Value
			else (data.Eggs :: any)[v.Type] or 0

		if have < v.Amount then
			return false
		end
	end
	return true
end

--- The next selected drive we have enough for
const function GetNext(data: Types.ClientStatCache): Drive?
	for _, name in DRIVES do
		if not StateConfig.rbc_buy_drives[name] then
			continue
		end

		const bundle = Remotes.GetBundle(`Robo Bear {name} Drive`, data)
		if not bundle or bundle.Requirements and not Remotes.StatTools.CheckReqs(data, bundle.Requirements :: any) then
			continue
		end

		if can_pay(bundle.Cost, data) then
			const honey = bundle.Cost[1]
			return { Name = name, Honey = if honey and honey.Category == "Honey" then honey.Amount else 0 }
		end
	end
	return nil
end

const function Buy(drive: Drive): boolean
	const bought = (Remotes.Event :: any).ItemPackageEvent("Purchase", {
		Category = "Bundle",
		Type = `Robo Bear {drive.Name} Drive`,
	})

	if bought then
		const console = assert(State.Console)
		console.Log(`Bought a {drive.Name} Drive`)
	end
	return bought and true or false
end

return {
	GetNext = GetNext,
	Buy = Buy,
}
