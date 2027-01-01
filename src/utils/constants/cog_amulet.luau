--- Buffs a Cog Amulet can have, from ReplicatedStorage.Amulets.
--- Every amulet has the capacity and one random buff from each group
export type AmuletBuff = {
	read Name: string,
	read Type: string,
	read Color: string?,
	read Tag: string?,
	--- Range over all tiers, in percent unless it's a flat number
	read Min: number,
	read Max: number,
	read Flat: boolean?,
}

export type AmuletGroup = {
	read Name: string,
	read Buffs: { AmuletBuff },
	--- Lower tiers don't have this group
	read MinTier: number?,
}

--- From worst to best
const TIERS = { "Bronze", "Silver", "Gold", "Diamond", "Supreme" }

const GROUPS: { AmuletGroup } = {
	{
		Name = "Bee Attack",
		Buffs = {
			{ Name = "Bee Attack", Type = "BeeAttackMultiplier", Min = 3, Max = 15 },
			{ Name = "Red Bee Attack", Type = "BeeAttack", Color = "Red", Min = 1, Max = 2, Flat = true },
			{ Name = "Blue Bee Attack", Type = "BeeAttack", Color = "Blue", Min = 1, Max = 2, Flat = true },
			{ Name = "Colorless Bee Attack", Type = "BeeAttack", Color = "Colorless", Min = 1, Max = 2, Flat = true },
		},
	},
	{
		Name = "Pollen",
		Buffs = {
			{ Name = "Red Pollen", Type = "PollenBonus", Color = "Red", Min = 5, Max = 30 },
			{ Name = "Blue Pollen", Type = "PollenBonus", Color = "Blue", Min = 5, Max = 30 },
			{ Name = "White Pollen", Type = "PollenBonus", Color = "White", Min = 5, Max = 30 },
			{ Name = "Pollen", Type = "PollenBonus", Min = 1, Max = 10 },
		},
	},
	{
		Name = "Ability Pollen",
		Buffs = {
			{ Name = "Flame Pollen", Type = "PollenBonus", Tag = "Flame", Min = 4, Max = 30 },
			{ Name = "Bubble Pollen", Type = "PollenBonus", Tag = "Bubble", Min = 4, Max = 30 },
			{ Name = "Bee Gather Pollen", Type = "PollenBonus", Tag = "Bee Gather", Min = 4, Max = 30 },
			{ Name = "Mark Ability Pollen", Type = "PollenBonus", Tag = "Mark Ability", Min = 8, Max = 20 },
			{ Name = "Event Bee Pollen", Type = "PollenBonus", Tag = "Event Bee", Min = 3, Max = 20 },
		},
	},
	{
		Name = "Special",
		MinTier = 4,
		Buffs = {
			{ Name = "Super-Crit Power", Type = "SuperCritPower", Min = 10, Max = 25 },
			{ Name = "Honey From Tokens", Type = "HoneyFromTokens", Min = 25, Max = 75 },
			{ Name = "Ability Token Lifespan", Type = "AbilityTokenLifespan", Min = 5, Max = 10 },
			{ Name = "Nectar", Type = "NectarMultiplier", Min = 5, Max = 5 },
		},
	},
	{
		Name = "Instant Conversion",
		Buffs = {
			{ Name = "Instant Red Conversion", Type = "PollenConversion", Color = "Red", Min = 1, Max = 5 },
			{ Name = "Instant Blue Conversion", Type = "PollenConversion", Color = "Blue", Min = 1, Max = 5 },
			{ Name = "Instant White Conversion", Type = "PollenConversion", Color = "White", Min = 1, Max = 5 },
		},
	},
}

const PREFIX = "amulet_cog_"

const function ConfigPrefix(name: string): string
	return PREFIX .. "buff_" .. string.lower((string.gsub(name, "[ %-]", "_")))
end

return {
	TIERS = TIERS,
	GROUPS = GROUPS,
	TIER_ID = PREFIX .. "tier",
	CAPACITY_ID = PREFIX .. "capacity",
	ConfigPrefix = ConfigPrefix,
}
