--- Fully grown planters drop extra items in some fields, or after some fields in a row, once per cooldown.
--- From bsswiki.org, the game doesn't have this list.
export type PlanterReward = {
	read ID: string,
	read Name: string,
	read Planter: string,
	read Fields: { string },
	read Days: number,
}

const Rewards: { PlanterReward } = {
	{
		ID = "neonberries",
		Name = "25 Neonberries",
		Planter = "Pesticide Planter",
		Fields = { "Stump Field", "Mountain Top Field", "Coconut Field" },
		Days = 7,
	},
	{
		ID = "glue",
		Name = "10 Glue",
		Planter = "Candy Planter",
		Fields = { "Stump Field", "Stump Field", "Stump Field" },
		Days = 7,
	},
	{
		ID = "stingers",
		Name = "10 Stingers",
		Planter = "Red Clay Planter",
		Fields = { "Clover Field", "Spider Field", "Cactus Field" },
		Days = 14,
	},
	{
		ID = "red_extracts",
		Name = "100 Red Extracts",
		Planter = "Heat-Treated Planter",
		Fields = { "Mushroom Field", "Strawberry Field", "Rose Field", "Pepper Patch" },
		Days = 30,
	},
	{
		ID = "blue_extracts",
		Name = "100 Blue Extracts",
		Planter = "Hydroponic Planter",
		Fields = { "Blue Flower Field", "Bamboo Field", "Pine Tree Forest", "Stump Field" },
		Days = 30,
	},
	{
		ID = "smoothies",
		Name = "10 Super Smoothies",
		Planter = "The Planter Of Plenty",
		Fields = { "Bamboo Field" },
		Days = 30,
	},
	{
		ID = "loaded_dice",
		Name = "1-2 Loaded Dice",
		Planter = "Tacky Planter",
		Fields = { "Mountain Top Field" },
		Days = 30,
	},
}

type WaxField = {
	read Planter: string,
	read Field: string,
	read Days: number,
}

const Swirled: { WaxField } = {
	{ Planter = "Plastic Planter", Field = "Coconut Field", Days = 30 },
	{ Planter = "Candy Planter", Field = "Cactus Field", Days = 36 },
	{ Planter = "Red Clay Planter", Field = "Sunflower Field", Days = 30 },
	{ Planter = "Blue Clay Planter", Field = "Spider Field", Days = 30 },
	{ Planter = "Tacky Planter", Field = "Pumpkin Patch", Days = 30 },
	{ Planter = "Petal Planter", Field = "Strawberry Field", Days = 30 },
}

const Caustic: { WaxField } = {
	{ Planter = "Plastic Planter", Field = "Rose Field", Days = 30 },
	{ Planter = "Candy Planter", Field = "Mountain Top Field", Days = 36 },
	{ Planter = "Red Clay Planter", Field = "Clover Field", Days = 30 },
	{ Planter = "Tacky Planter", Field = "Bamboo Field", Days = 30 },
	{ Planter = "Petal Planter", Field = "Dandelion Field", Days = 30 },
}

const function to_rewards(kind: string, list: { WaxField }): { PlanterReward }
	const rewards: { PlanterReward } = {}
	for _, wax in list do
		table.insert(rewards, {
			ID = `{kind:lower()}_{wax.Planter}`,
			Name = `{kind} Wax`,
			Planter = wax.Planter,
			Fields = { wax.Field },
			Days = wax.Days,
		})
	end
	return rewards
end

const function get_planters(list: { WaxField }): { string }
	const names: { string } = {}
	for _, wax in list do
		table.insert(names, wax.Planter)
	end
	return names
end

return {
	Rewards = Rewards,
	Swirled = to_rewards("Swirled", Swirled),
	Caustic = to_rewards("Caustic", Caustic),

	SwirledPlanters = get_planters(Swirled),
	CausticPlanters = get_planters(Caustic),
}
