--!strict
-- How the legs of each bipod fold: where they turn, from where it mounts, and which
-- meshes go with them. They lie ahead under the barrel, and come down when the gun
-- is rested (View/GunParts). One that is missing here is folded in its model already, or
-- (bipod_menhir) has a strut that would stick out of the gun.
export type Hinge = {
	at: Vector3?, -- nil for one that belongs to the gun: the gun's own point Bipod
	legs: { [string]: boolean },
	slides: number?, -- it doesn't turn, its legs go up into the grip this far
}

local Hinges = {}

local PAIR: { [string]: boolean } = { LegLeft = true, LegRight = true }
local WHOLE: { [string]: boolean } = { Bipod = true } -- one mesh, with its clamp

Hinges.list = {
	bipod_fern = { at = Vector3.new(0, -0.065, 0), legs = PAIR },
	bipod_fern_rail = { at = Vector3.new(0, -0.07, 0), legs = PAIR },
	bipod_marshal = { at = Vector3.new(0, -0.04, 0), legs = WHOLE },
	bipod_rampart_grip = { at = Vector3.zero, legs = { Legs = true }, slides = 0.24 },
	bipod_ridge = { at = Vector3.new(0, -0.17, -0.07), legs = PAIR },
	bipod_strider = { at = Vector3.new(0, -0.11, 0), legs = PAIR },
	bipod_vd54 = { at = Vector3.new(0, -0.06, 0), legs = WHOLE },
	bipod_anvil = { legs = WHOLE },
	bipod_boreal = { legs = WHOLE },
	bipod_colossus = { legs = WHOLE },
	bipod_verdict = { legs = WHOLE },
} :: { [string]: Hinge }

-- The legs folded, as a change to where the model has them open. `at` is where they turn.
function Hinges.folded(hinge: Hinge, at: Vector3): CFrame
	if hinge.slides then
		return CFrame.new(0, hinge.slides, 0)
	end
	return CFrame.new(at) * CFrame.Angles(math.pi / 2, 0, 0) * CFrame.new(-at)
end

return Hinges
