const Types = require("@s/types")

export type LobPath = {
	read BALL_DIAMETER: number,

	read Make: (
		start: Vector3,
		goal: Vector3,
		floor_y: number,
		top_y: number?,
		peak_height: number?,
		flight_time: number?
	) -> Types.LobFlight,
	read MakeFrom: (
		pos: Vector3,
		velocity: Vector3,
		gravity: number,
		floor_y: number,
		top_y: number?
	) -> Types.LobFlight,

	--- Returns "Wall" or "Land" and how long after the start of the flight it happens
	read NextTurn: (
		flight: Types.LobFlight,
		radius: number,
		walls: Types.LobWalls?,
		can_bounce: boolean
	) -> (string?, number?),
	read Reflect: (
		flight: Types.LobFlight,
		age: number,
		walls: Types.LobWalls,
		radius: number
	) -> (Vector3, Vector3),
	read Rebound: (flight: Types.LobFlight, radius: number) -> (number, Vector3, Vector3),
}
