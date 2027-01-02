const Types = require("@s/types")

export type CacheNumberMap = { [string]: number? }

export type CacheTotals = {
	GBCRem: number?,
	Kills: CacheNumberMap,
	QuestPoolCounts: { [string]: number },
}

export type HiveBalloonData = {
	Pollen: number,
	LastDecayUpdate: number,
	PollenReached: number,
}

export type AbilityData = {
	StartTime: number,
	UseTime: number,
	OnCooldown: boolean,
	TriggerValues: { number },
}

export type BeeFile = {
	Type: string,
	Lvl: number,
	Bond: number?,
	Mutas: { unknown }?,
	Traits: { string }?,
	Equips: { unknown }?,
}

--- Honeycomb.x1.y1
export type HoneycombData = { [string]: { [string]: BeeFile? }? }

export type AmuletMod = {
	read Op: string?,
	read Type: string,
	read Value: number,
	read Params: {
		read Color: string?,
		read Tag: string?,
		read Zone: string?,
		read Ability: string?,
	}?,
}

export type Amulet = {
	--- Name with the tier
	read Type: string,
	read Mods: { AmuletMod },
}

export type BeequipFile = {
	T: Types.BeequipTypeName,
	Q: number,
	IDs: { number },

	--waxes: type, if it worked, roll
	W: { { number | boolean } }?,
}

export type BeequipEntry = BeequipFile & {
	File: BeequipFile?,
}

export type BlenderOrder = {
	Recipe: string,
	Count: number,
	StartTime: number,
}

export type ClientStatCache = {
	Abilities: { [string]: AbilityData? },
	Accessories: { string },
	Amulets: { [string]: Amulet? }?,
	Beequips: {
		Case: { BeequipEntry },
		Storage: { BeequipEntry },
		Inbox: { BeequipEntry },
	},
	BlenderState: BlenderOrder?,
	Collectors: { string },
	Eggs: { [Types.EggTypeName]: number? },
	EquippedParachute: string,
	EquippedSprinkler: string,
	Groups: { number },
	HiveBalloon: HiveBalloonData?,
	LoadTime: number?,
	OfflineProgressTime: number?,
	PlaytimeAtLoad: number?,
	Honeycomb: HoneycombData?,
	MiscInfo: {
		DBDrives: { Counts: { number } }?,
	},
	MonsterHPs: {
		["Stump Snail"]: number?,
		["Commando Chick"]: number?,
	}?,
	MonsterTimes: CacheNumberMap,
	PlayerActiveTimes: CacheNumberMap,
	RoboChallenges: { ActiveChallenge: Types.RBCChallenge? }?,
	Quests: {
		Active: { { Name: string, StartValues: { number } } },
		Completed: { string },
		PoolTimers: CacheNumberMap,
		PoolLastQuests: { [string]: string? },
	},
	Settings: {
		PlayerActivesBar: { string }?,
		RollToGifted: boolean?,
		RollToLegendary: boolean?,
		RollToMythic: boolean?,
		MusicMuted: boolean?,
		PollenPopUps: boolean?,
		PollenTextLarge: boolean?,
		Hotkeys: boolean?,
		MConvHotkey: boolean?,
		TRequests: boolean?,
		HideGlitchFX: boolean?,
		HideOtherBees: boolean?,
		HoneysuckleOn: boolean?,
		HideAds: boolean?,
	},
	Stickers: {
		BookSize: number,
		Book: { [number]: { number }? },
		Inbox: { [number]: { number }? },

		SpreadID: number,
		SpreadEpoch: number,

		Stack: {
			IDs: { number },
			LastAddTime: number,
			LastActivateTime: number,
		},
	},
	Totals: CacheTotals,
	SystemTimes: CacheNumberMap,
	ToyTimes: CacheNumberMap,
	ToyPlaytimes: CacheNumberMap?,
	WindShrine: { WindyFavor: number? }?,
}
