--- Buffs every amulet can have, from ReplicatedStorage.Amulets
export type AmuletBuff = {
	read Name: string,
	read Type: string,
	read Color: string?,
	read Tag: string?,
	read Zone: string?,
	read Ability: string?,
	--- Range over all tiers, in percent unless it's a flat number
	read Min: number,
	read Max: number,
	read Flat: boolean?,
}

export type AmuletGroup = {
	read Name: string,
	read Buffs: { AmuletBuff },
	--- How many of them an amulet can get, for every tier from worst to best
	read Count: { number },
}

--- A buff which every amulet of this kind has
export type AmuletBase = {
	read Name: string,
	read ID: string,
	read Type: string,
	read Zone: string?,
	read Min: number,
	read Max: number,
	read Thousands: boolean?,
}

export type AmuletKind = {
	--- What the game calls it
	read Group: string,
	--- End of its name, without the tier
	read Title: string,
	--- Switch to take new ones, and what the ids of its other settings start with
	read ID: string,
	--- From worst to best, nil if there's only one
	read Tiers: { string }?,
	read Bases: { AmuletBase },
	read Groups: { AmuletGroup },
}

const TIERS = { "Bronze", "Silver", "Gold", "Diamond", "Supreme" }
const STICK_BUG_TIERS = { "Bronze", "Silver", "Gold", "Diamond" }

const function pollen(name: string, min: number, max: number): AmuletBuff
	return { Name = `{name} Pollen`, Type = "PollenBonus", Color = name, Min = min, Max = max }
end

const function tagged(name: string, min: number, max: number): AmuletBuff
	return { Name = `{name} Pollen`, Type = "PollenBonus", Tag = name, Min = min, Max = max }
end

const function field_pollen(min: number, max: number, fields: { string }): { AmuletBuff }
	const buffs: { AmuletBuff } = {}
	for _, field in fields do
		table.insert(buffs, { Name = field, Type = "PollenBonus", Zone = field, Min = min, Max = max })
	end
	return buffs
end

const function passive(name: string): AmuletBuff
	return { Name = name, Type = "PlayerAbility", Ability = name, Min = 1, Max = 1, Flat = true }
end

const function bee_attack(color: string?, max: number): AmuletBuff
	return {
		Name = if color then `{color} Bee Attack` else "Bee Attack",
		Type = "BeeAttack",
		Color = color,
		Min = 1,
		Max = max,
		Flat = true,
	}
end

const Ant: AmuletKind = {
	Group = "Ant",
	Title = "Ant Amulet",
	ID = "amulet_ant",
	Tiers = TIERS,
	Bases = {
		{ Name = "Convert Rate", ID = "convert_rate", Type = "BaseProductionRate", Min = 15, Max = 110 },
	},
	Groups = {
		{
			Name = "Pollen",
			Count = { 2, 2, 2, 2, 2 },
			Buffs = { pollen("Red", 1, 30), pollen("Blue", 1, 30), pollen("White", 1, 30) },
		},
		{
			Name = "Special",
			Count = { 0, 1, 1, 2, 3 },
			Buffs = {
				{ Name = "Critical Chance", Type = "CriticalChance", Min = 1, Max = 3 },
				{ Name = "Critical Power", Type = "CriticalPower", Min = 5, Max = 50 },
				{ Name = "Movespeed", Type = "PlayerMovespeed", Min = 1, Max = 3, Flat = true },
				bee_attack(nil, 1),
				{ Name = "Pollen", Type = "PollenBonus", Min = 1, Max = 5 },
			},
		},
	},
}

const Cog: AmuletKind = {
	Group = "Cog",
	Title = "Cog Amulet",
	ID = "amulet_cog",
	Tiers = TIERS,
	Bases = {
		{ Name = "Capacity", ID = "capacity", Type = "ContainerSpace", Min = 0, Max = 250, Thousands = true },
	},
	Groups = {
		{
			Name = "Bee Attack",
			Count = { 1, 1, 1, 1, 1 },
			Buffs = {
				{ Name = "Bee Attack", Type = "BeeAttackMultiplier", Min = 3, Max = 15 },
				bee_attack("Red", 2),
				bee_attack("Blue", 2),
				bee_attack("Colorless", 2),
			},
		},
		{
			Name = "Pollen",
			Count = { 1, 1, 1, 1, 1 },
			Buffs = {
				pollen("Red", 5, 30),
				pollen("Blue", 5, 30),
				pollen("White", 5, 30),
				{ Name = "Pollen", Type = "PollenBonus", Min = 1, Max = 10 },
			},
		},
		{
			Name = "Ability Pollen",
			Count = { 1, 1, 1, 1, 1 },
			Buffs = {
				tagged("Flame", 4, 30),
				tagged("Bubble", 4, 30),
				tagged("Bee Gather", 4, 30),
				tagged("Mark Ability", 8, 20),
				tagged("Event Bee", 3, 20),
			},
		},
		{
			Name = "Special",
			Count = { 0, 0, 0, 1, 1 },
			Buffs = {
				{ Name = "Super-Crit Power", Type = "SuperCritPower", Min = 10, Max = 25 },
				{ Name = "Honey From Tokens", Type = "HoneyFromTokens", Min = 25, Max = 75 },
				{ Name = "Ability Token Lifespan", Type = "AbilityTokenLifespan", Min = 5, Max = 10 },
				{ Name = "Nectar", Type = "NectarMultiplier", Min = 5, Max = 5 },
			},
		},
		{
			Name = "Instant Conversion",
			Count = { 1, 1, 1, 1, 1 },
			Buffs = {
				{ Name = "Instant Red Conversion", Type = "PollenConversion", Color = "Red", Min = 1, Max = 5 },
				{ Name = "Instant Blue Conversion", Type = "PollenConversion", Color = "Blue", Min = 1, Max = 5 },
				{ Name = "Instant White Conversion", Type = "PollenConversion", Color = "White", Min = 1, Max = 5 },
			},
		},
	},
}

const KingBeetle: AmuletKind = {
	Group = "King Beetle",
	Title = "King Beetle Amulet",
	ID = "amulet_kb",
	Bases = {
		{ Name = "Convert Rate", ID = "convert_rate", Type = "BaseProductionRate", Min = 25, Max = 100 },
	},
	Groups = {
		{
			Name = "Bee Attack",
			Count = { 1 },
			Buffs = { bee_attack("Red", 1), bee_attack("Blue", 1), bee_attack(nil, 1) },
		},
		{
			Name = "Field Pollen",
			Count = { 2 },
			Buffs = field_pollen(20, 100, {
				"Mushroom Field",
				"Blue Flower Field",
				"Clover Field",
				"Strawberry Field",
				"Bamboo Field",
			}),
		},
	},
}

const Shell: AmuletKind = {
	Group = "Shell",
	Title = "Shell Amulet",
	ID = "amulet_snail",
	Tiers = TIERS,
	Bases = {
		{ Name = "Goo", ID = "goo", Type = "GooAmount", Min = 1, Max = 15 },
		{ Name = "Stump Field", ID = "stump", Type = "PollenBonus", Zone = "Stump Field", Min = 10, Max = 65 },
	},
	Groups = {
		{
			Name = "Special",
			Count = { 1, 2, 2, 2, 2 },
			Buffs = {
				{ Name = "Honey From Tokens", Type = "HoneyFromTokens", Min = 10, Max = 50 },
				{ Name = "Bond From Battle", Type = "BattleBondMultiplier", Min = 1, Max = 20 },
				{ Name = "Convert Amount", Type = "BaseConversionRate", Min = 2, Max = 25, Flat = true },
				{ Name = "Defense", Type = "DamageReduction", Min = 2, Max = 5 },
				tagged("Tool", 1, 20),
				{ Name = "Pollen", Type = "PollenBonus", Min = 1, Max = 5 },
				pollen("White", 8, 40),
				{ Name = "Goo Conversion", Type = "GooConversion", Min = 2, Max = 10 },
			},
		},
		{
			Name = "Field Pollen",
			Count = { 1, 1, 2, 2, 3 },
			Buffs = field_pollen(5, 30, {
				"Cactus Field",
				"Pineapple Patch",
				"Pumpkin Patch",
				"Dandelion Field",
				"Clover Field",
				"Spider Field",
				"Sunflower Field",
			}),
		},
	},
}

const StickBug: AmuletKind = {
	Group = "Stick Bug",
	Title = "Stick Bug Amulet",
	ID = "amulet_sb",
	Tiers = STICK_BUG_TIERS,
	Bases = {
		{ Name = "Capacity", ID = "capacity", Type = "ContainerSpace", Min = 0, Max = 300, Thousands = true },
		{ Name = "Convert Rate", ID = "convert_rate", Type = "BaseProductionRate", Min = 5, Max = 25 },
	},
	Groups = {
		{
			Name = "Pollen",
			Count = { 1, 1, 1, 1 },
			Buffs = {
				pollen("Red", 10, 30),
				pollen("Blue", 10, 30),
				pollen("White", 10, 30),
				{ Name = "Pollen", Type = "PollenBonus", Min = 1, Max = 10 },
			},
		},
		{
			Name = "Special",
			Count = { 1, 1, 1, 1 },
			Buffs = {
				{ Name = "Honey From Tokens", Type = "HoneyFromTokens", Min = 20, Max = 100 },
				{ Name = "Bee Attack Percent", Type = "BeeAttackMultiplier", Min = 3, Max = 10 },
				tagged("Red Bomb", 10, 30),
				tagged("Blue Bomb", 10, 30),
				tagged("Buzz Bomb", 10, 30),
				tagged("Bomb", 5, 15),
			},
		},
		{
			Name = "Color Bee Attack",
			Count = { 1, 1, 1, 1 },
			Buffs = { bee_attack("Red", 2), bee_attack("Blue", 2) },
		},
		{
			Name = "Combat",
			Count = { 0, 1, 1, 1 },
			Buffs = {
				{ Name = "Monster Respawn Time", Type = "MonsterCooldownReduction", Min = 1, Max = 10 },
				{ Name = "Bond From Battle", Type = "BattleBondMultiplier", Min = 2, Max = 15 },
				bee_attack(nil, 1),
			},
		},
		{
			Name = "Rare (1% Chance)",
			Count = { 1, 1, 1, 1 },
			Buffs = { tagged("Tool", 1, 20) },
		},
	},
}

const Moon: AmuletKind = {
	Group = "Moon",
	Title = "Moon Amulet",
	ID = "amulet_moon",
	Bases = {
		{ Name = "Capacity", ID = "capacity", Type = "ContainerSpace", Min = 0, Max = 250, Thousands = true },
	},
	Groups = {
		{
			Name = "Bonus",
			Count = { 1 },
			Buffs = {
				{ Name = "Bond From Treats", Type = "TreatBondMultiplier", Min = 3, Max = 10 },
				pollen("White", 20, 50),
			},
		},
		{
			Name = "Special",
			Count = { 1 },
			Buffs = {
				{ Name = "Pollen", Type = "PollenBonus", Min = 1, Max = 5 },
				{ Name = "Honey Per Pollen", Type = "PollenValue", Min = 2, Max = 8 },
				{ Name = "Instant Conversion", Type = "PollenConversion", Min = 1, Max = 5 },
				{ Name = "Bond From Battle", Type = "BattleBondMultiplier", Min = 5, Max = 12 },
				tagged("Tool", 10, 20),
				tagged("Bee Gather", 10, 25),
				{ Name = "Pineapple Patch", Type = "PollenBonus", Zone = "Pineapple Patch", Min = 50, Max = 150 },
			},
		},
		{
			Name = "Rare (1-2% Chance)",
			Count = { 2 },
			Buffs = {
				{ Name = "Ticket Chance", Type = "TicketChance", Min = 1, Max = 5 },
				{ Name = "Movement Collection", Type = "MovementCollection", Min = 1, Max = 3, Flat = true },
			},
		},
	},
}

const Star: AmuletKind = {
	Group = "Star",
	Title = "Star Amulet",
	ID = "amulet_star",
	Tiers = TIERS,
	Bases = {},
	Groups = {
		{
			Name = "Passives",
			--a Diamond one has a 1% chance for Guiding Star or Star Shower
			Count = { 0, 0, 0, 0, 2 },
			Buffs = {
				passive("Guiding Star"),
				passive("Pop Star"),
				passive("Star Shower"),
				passive("Gummy Star"),
				passive("Scorching Star"),
				passive("Star Saw"),
			},
		},
		{
			Name = "Buffs",
			Count = { 2, 3, 4, 5, 5 },
			Buffs = {
				{ Name = "Convert Rate", Type = "BaseProductionRate", Min = 5, Max = 25 },
				{ Name = "Pollen", Type = "PollenBonus", Min = 5, Max = 20 },
				pollen("Red", 15, 70),
				pollen("Blue", 15, 70),
				pollen("White", 15, 70),
				{ Name = "Bee Ability Rate", Type = "BeeAbilityRate", Min = 1, Max = 7 },
				{ Name = "Critical Chance", Type = "CriticalChance", Min = 1, Max = 7 },
				tagged("Bee Gather", 15, 70),
				{ Name = "Instant Conversion", Type = "PollenConversion", Min = 3, Max = 12 },
			},
		},
	},
}

const function to_id(name: string): string
	return string.lower((string.gsub(string.gsub(name, "%s*%(.*%)", ""), "[ %-]", "_")))
end

const function BuffID(kind: AmuletKind, name: string): string
	return `{kind.ID}_buff_{to_id(name)}`
end

const function CountID(kind: AmuletKind, group: AmuletGroup): string
	return `{kind.ID}_count_{to_id(group.Name)}`
end

const function BaseID(kind: AmuletKind, base: AmuletBase): string
	return `{kind.ID}_{base.ID}`
end

const function TierID(kind: AmuletKind): string
	return `{kind.ID}_tier`
end

return {
	Kinds = {
		Ant = Ant,
		Cog = Cog,
		KingBeetle = KingBeetle,
		Shell = Shell,
		StickBug = StickBug,
		Moon = Moon,
		Star = Star,
	},
	Tiers = TIERS,
	StickBugTiers = STICK_BUG_TIERS,

	List = { Ant, Cog, KingBeetle, Shell, StickBug, Moon, Star },

	BuffID = BuffID,
	CountID = CountID,
	BaseID = BaseID,
	TierID = TierID,
}
