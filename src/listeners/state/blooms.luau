const Types = require("@s/types")

export type BloomSpawnData = {
	read ID: number,
	read Pos: Vector3,
	read Petals: { string }?,
	--- Server time
	read ExpirationTime: number?,
	read LifeTime: number?,
}

export type Bloom = {
	read Position: Vector3,
	read Petals: { string }?,
	--- Server time when it disappears if it isn't popped before
	read End: number,
	Field: string?,
}

export type BloomsState = {
	Bloom: { [number]: Bloom? },
}

return function(items: Types.ItemsState)
	items.Bloom = {}
end
