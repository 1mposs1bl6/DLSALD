const Types = require("@s/types")

--FX
export type ShowerEventData = {
	read Target: Player,
	read Pos: Vector3,
}

export type ShowerData = {
	read Start: number,
	read End: number,
	Field: string?,
}

export type PetalEventData = {
	read ZoneName: string,
	read GoalPos: Vector3,
	read Duration: number,
	read Color: string?,
}

export type LobId = number | string

export type LobWalls = {
	read MinX: number,
	read MaxX: number,
	read MinZ: number,
	read MaxZ: number,
	read Round: boolean?,
}

export type LobFlight = {
	read GoalX: number,
	read GoalZ: number,
	read FloorY: number,
	read TopY: number,
	read Gravity: number,
	read TimeFloor: number,
}

--- A new lob, or an update to one if it has Caught or Bounce
export type LobEventData = {
	read ID: LobId?,
	read Icon: string?,
	read Start: Vector3?,
	read Goal: Vector3?,
	read FloorY: number?,
	read TopY: number?,
	read PeakHeight: number?,
	read FlightTime: number?,
	read StartTime: number?,
	read Size: number?,
	read Walls: LobWalls?,
	read WallBounces: number?,
	read GroundBounces: number?,

	read Caught: LobId?,

	read Bounce: LobId?,
	read Pos: Vector3?,
	read Velocity: Vector3?,
	read Gravity: number?,
}

export type LobSpot = {
	read Pos: Vector3,
	read End: number,
}

export type LobData = {
	--- When it lands for the last time
	End: number,
	Pos: Vector3,
	Field: string?,
	read Icon: string?,
	--- Where it can be caught, in the order it lands
	--- When it lands at Pos
	Land: number?,
	read Spots: { LobSpot },
}

export type BubbleEventData = {
	read Action: string?,
	read ID: number,
	read Pos: Vector3,
	read Gold: boolean?,
	read Dur: number?,
}

export type BubbleData = {
	Field: string?,
	read Position: Vector3,
	read End: number,
	Gold: boolean?,
}

export type CogSawEventData = {
	read Pos1: Vector3,
	read Pos2: Vector3,
	read EndTime: number,
}

export type CogSawData = {
	read Start: Vector3,
	read EndPos: Vector3,
	read End: number,
}

export type CoconutEventData = {
	read Target: Player?,
	read Friendly: boolean?,
	read Radius: number,
	read Pos: Vector3,
	read FallDuration: number,
	read Dur: number,

	read Combo: boolean?,
	read Points: number?,
}

export type CoconutData = {
	read Start: number,
	read End: number,
	Field: string?,
}

export type ComboCoconutData = {
	read End: number,
	read Points: number,
	Field: string?,
}

export type TargetEventData = {
	read Action: string,
	read Player: Player?,
	read Pos: Vector3,
	read ID: number,
	read FEID: number,
	read Mark: boolean?,
	--- First ID of a finished set
	read BeamID: number?,
}

export type TargetData = {
	read Field: string,
	read Position: Vector3,
	read End: number,
	--- It has to be activated before this
	read Shot: number,
	read Mark: boolean?,
	--- Confirmed by the server
	Touched: boolean?,
	--- Last time we were on it
	Stepped: number?,
}

export type FlameEventData = {
	read A: string,
	read PID: number,
	read P: Vector3,
	read T: number,
	read D: boolean?,
}

export type FlameData = {
	read Position: Vector3,
	Active: boolean,
	Dark: boolean?,
	End: number,
	Field: string?,
}

--Events
export type GuidingStarData = {
	Field: string?,
}

export type FuzzbombData = {
	read Plane: BasePart,
	Field: string?,
}

export type ParticlesState = {
	Avoid: Types.AvoidMap,
	Shower: { [Vector3]: ShowerData? },
	Lob: { [Types.LobId]: Types.LobData? },
	Bubble: { [number]: BubbleData? },
	CogSaw: { [CogSawData]: boolean? },
	Flame: { [Vector3]: FlameData? },

	CrabCoconut: { [Vector3]: CoconutData? },
	ComboCoconut: { [Vector3]: ComboCoconutData? },
	Coconut: { [Vector3]: CoconutData? },

	Precise: { [number]: TargetData? },

	Guiding: { [Instance]: GuidingStarData? },
	Fuzzbomb: { [Instance]: FuzzbombData? },
}

return function(items: Types.ItemsState)
	items.Avoid = {}

	--FX
	items.Shower = {}
	items.Lob = {}
	items.Bubble = {}
	items.CogSaw = {}
	items.Flame = {}

	items.CrabCoconut = {}
	items.ComboCoconut = {}
	items.Coconut = {}

	items.Precise = {}

	--Events
	items.Guiding = {}
	items.Fuzzbomb = {}
end
