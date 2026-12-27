const Types = require("@s/types")

export type ItemData = {
	Name: Types.Material | "Sprinkler Builder" | "Coconut" | "Whirligig" | "Magic Bean",
}

export type EquipData = {
	Type: string,
	Category: "Accessory" | "Collector",
}

export type Events = {
	-- RemoteEvents
	PlayerActivesCommand: (data: ItemData) -> (),
	StickerPrinterActivate: (egg_name: string) -> (),
	PlayerSettingsEvent: (setting: string, value: boolean) -> (),

	-- RemoteFunctions
	ItemPackageEvent: (action: string, data: EquipData) -> boolean,
	ConstructHiveCellFromEgg: (
		x: number,
		y: number,
		item: string,
		amount: number?,
		until_gifted: boolean?
	) -> (number?, boolean?, Types.HoneycombData?, { unknown }?, Types.CacheNumberMap?),
}
