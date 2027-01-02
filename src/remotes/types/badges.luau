const Types = require("@s/types")

export type BadgeSet = {
	read Name: string,
	read Count: number,
	read Task: { read Type: string, read Zone: string? },
}

export type BadgeSetData = {
	read Collectible: boolean?,
	read CurrentAmount: number?,
	read GoalAmount: number?,
	read NextTier: number?,
	read LastTier: number?,
}

export type Badges = {
	GetSets: () -> { [string]: BadgeSet },
	GetSetData: (name: string, data: Types.ClientStatCache) -> BadgeSetData?,
}
