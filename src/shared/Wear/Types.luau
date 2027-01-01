--!strict
-- What the fitting rule knows about a worn item's model. The lists of these in
-- Shapes/ are measured from the models by tools/wear/shapes.py.

-- One mesh. Centre and size are studs, from the centre of the body part.
export type Piece = {
	name: string,
	body: string, -- the R15 part it moves with
	centre: Vector3,
	size: Vector3,
}

-- How a helmet part sits on one helmet.
export type Seat = {
	move: Vector3,
	scale: Vector3?, -- about the centre of the head
	turn: number?, -- degrees, front up and back down
	slide: number?, -- forward along a night vision mount's arm
}

export type Shape = {
	kind: string, -- "helmet", "rig", ...; "hp" is a helmet part
	pieces: { Piece },
	colourOf: string?, -- a helmet that takes the same parts as this one
	-- Maps of how far torso gear sticks out and where it starts (see Surface).
	surface: { [string]: string }?,
	lens: { name: string, alpha: number }?,
	-- Pieces that swing up out of the way. Models are made in the up position.
	hinge: { pivot: Vector3, up: number, moving: { string } }?,
	window: number?, -- degrees one sees through a visor that is down, top to bottom
	slides: { string }?,
	mount: string?, -- sits on this helmet part instead of on the helmet
	-- What is in the way of what on a head (see Rules).
	ears: boolean?, -- hard shell over the ears
	face: boolean?, -- hard shell or a visor in front of the face
	sticksOut: boolean?, -- a mask too long to go behind one
	clashes: { string }?, -- kinds or ids that can't be worn with it
	tint: { [string]: string }?, -- clothes: hex colour for the body underneath
	fits: { [string]: Seat }?, -- helmet parts: the helmets it can go on
}

-- Where one mesh goes: `offset` from the centre of `body`, stretched to `size`.
export type Placed = {
	item: string,
	name: string,
	body: string,
	offset: CFrame,
	size: Vector3,
}

return nil
