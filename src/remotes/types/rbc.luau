export type RBCTask = {
	read Type: string,
	read Zone: string?,
	read Color: string?,
	read Tag: string?,
	read MonsterType: string?,
	read Amount: number?,
}

export type RBCQuest = {
	read Tasks: { RBCTask },
	--- Cogs
	read Reward: number?,
}

--- Position of the bee in the hive
export type RBCBeeOption = { string | number }

--- Name, cost and if it's locked
export type RBCUpgradeOption = { any }

export type RBCChallenge = {
	read Round: number,
	read RoundState: (string | boolean)?,
	read QuestRerolls: number?,
	read RoundBeeRerolls: number?,
	read RoundUpgradeRerolls: number?,
	read ActiveQuest: RBCQuest?,
	read ActiveBees: { [string]: { [string]: unknown } }?,
	--- Name and level
	read ActiveUpgrades: { { any } }?,
}

export type RBCConstants = {
	read GetBeeRerollCost: (rerolls: number, round: number) -> number,
	read GetUpgradeRerollCost: (rerolls: number, round: number) -> number,
}

export type RBCUpgrades = {
	read GetUpgrades: () -> {
		[string]: {
			read MaxStacks: number?,
			read Rarity: string?,
			read BuffMods: { { read Type: string, read Value: number?, read MinValue: number? } }?,
		}?,
	},
}

--- Made by ReplicatedStorage.LocalAnimation.LocalCogmowers
export type MowerEntity = {
	read Alive: boolean,
	read Moving: boolean,
	read Pos: Vector3,
	read PosNext: Vector3?,
	read Movespeed: number,
}

export type MowerInstance = {
	read Entity: MowerEntity?,
	read Model: Model,
}

export type BeeTypes = {
	read Get: (self: BeeTypes, name: string) -> { read ColorType: string? }?,
}
