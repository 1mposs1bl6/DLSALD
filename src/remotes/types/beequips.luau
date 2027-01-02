export type BeequipMod = {
	read Stat: string?,
	read Type: string?,
	read Op: string?,
	read Params: { [string]: unknown }?,
	read Value: number,
	read FromUpgrade: number?,
}

export type BeequipTools = {
	read MAX_WAXES: number,
	read InspectorSetFile: (...unknown) -> ...unknown,

	Clone: (file: unknown) -> any,
	GetModifiers: (file: unknown) -> ({ BeequipMod }?, { BeequipMod }?, { { string } }?),
	Describe: (mod: BeequipMod, value: number) -> string,
}

export type BundleCost = {
	read Category: string,
	read Type: string?,
	read Amount: number,
}

export type Bundle = {
	read Cost: { BundleCost },
	read Requirements: { unknown }?,
}
