--- Lists what each wax could do to a beequip.
--- The game rolls a number from 1 to 32 for every wax and the upgrades only depend on that,
--- so all results are known, but not which one it will be.
const Types = require("@s/types")
const Remotes = require("@s/remotes")
const BeequipTools = Remotes.BeequipTools

const ROLLS = 32
const MAX_LINES = 8

type Wax = {
	read ID: number,
	read Name: string,
	read Chance: string,
}

const WAXES: { Wax } = {
	{ ID = 1, Name = "Soft Wax", Chance = "always works" },
	{ ID = 2, Name = "Hard Wax", Chance = "works 60% of the time" },
	{ ID = 3, Name = "Caustic Wax", Chance = "works 25% of the time, or destroys it" },
}

type Upgrades = {
	[string]: { Mod: Types.BeequipMod, Amount: number }?,
}

const function get_key(mod: Types.BeequipMod): string
	local key = mod.Stat or `{mod.Type}|{mod.Op}`
	if mod.Params then
		for name, value in mod.Params do
			key ..= `|{name}:{tostring(value)}`
		end
	end
	return key
end

--- How much waxes added to each stat
const function get_upgrades(file: unknown): (Upgrades, { [string]: boolean? })
	const upgrades: Upgrades = {}
	const abilities: { [string]: boolean? } = {}
	const mods, bonuses, names = BeequipTools.GetModifiers(file)

	for _, list in { mods or {}, bonuses or {} } do
		for _, mod in list do
			if mod.FromUpgrade then
				upgrades[get_key(mod)] = { Mod = mod, Amount = mod.FromUpgrade }
			end
		end
	end

	for _, ability in names or {} do
		abilities[ability[1]] = true
	end
	return upgrades, abilities
end

--- Returns nil if there's no free wax slot
const function Predict(file: any): string?
	const history = file.W or {}
	if #history >= BeequipTools.MAX_WAXES then
		return nil
	end

	const before, old_abilities = get_upgrades(file)
	const lines: { string } = {}

	for _, wax in WAXES do
		const counts: { [string]: number } = {}
		const copy = BeequipTools.Clone(file)

		for roll = 1, ROLLS do
			const new_history = table.clone(history)
			table.insert(new_history, { wax.ID, true, roll })
			copy.W = new_history

			const after, abilities = get_upgrades(copy)
			for key, upgrade in after do
				const old = before[key]
				const gain = upgrade.Amount - (if old then old.Amount else 0)
				if gain > 1e-9 then
					const text = BeequipTools.Describe(upgrade.Mod, gain)
					counts[text] = (counts[text] or 0) + 1
				end
			end

			for name in abilities do
				if not old_abilities[name] then
					const text = `+Ability: {name}`
					counts[text] = (counts[text] or 0) + 1
				end
			end
		end

		const sorted: { string } = {}
		for text in counts do
			table.insert(sorted, text)
		end
		table.sort(sorted, function(a, b)
			return if counts[a] ~= counts[b] then counts[a] > counts[b] else a < b
		end)

		table.insert(lines, `{wax.Name} ({wax.Chance}):`)
		for i, text in sorted do
			if i > MAX_LINES then
				table.insert(lines, `  and {#sorted - MAX_LINES} rarer results`)
				break
			end
			table.insert(lines, string.format("  %d%%  %s", math.round(counts[text] / ROLLS * 100), text))
		end

		if #sorted == 0 then
			table.insert(lines, "  nothing")
		end
	end
	return table.concat(lines, "\n")
end

return {
	Predict = Predict,
}
