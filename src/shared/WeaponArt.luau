--!strict
-- How to rig imported gun meshes. Pure data module.
--
-- Art arrives as a plain imported Model (MeshParts named after the Blender
-- objects) under ReplicatedStorage.Assets.Weapons.<itemId>. AssetRig scales it
-- to `length` studs, colours each part, adds an invisible "Handle" and the
-- attachments GunModel expects (Muzzle, AimPoint, grips, Mount_<slot>).
--
-- Points are measured on the side render of the gun (preview_side.png): `x`
-- and `y` are pixels, with the stock on the left and the muzzle on the right.
-- `profile` gives the render's stock x, muzzle x, top y and bottom y, so the
-- pixels map onto the model's bounding box. `side` is studs to the gun's right.

export type Point = { x: number, y: number, side: number? }

export type PartLook = {
	color: { number }, -- RGB 0-255
	material: string, -- Enum.Material name
}

export type Rig = {
	length: number, -- studs from butt to muzzle
	-- Parts that give the barrel direction: from `rearPart` towards `frontPart`.
	rearPart: string,
	frontPart: string,
	profile: { stockX: number, muzzleX: number, topY: number, bottomY: number },
	points: { [string]: Point },
	-- Optional: the tip of the front sight. AimPoint (the rear sight) then looks
	-- at it, so aiming lines up the sight picture rather than the bore.
	sightFront: Point?,
	looks: { [string]: PartLook },
	defaultLook: PartLook,
}

local WeaponArt = {}

local rigs: { [string]: Rig } = {
	ar556_sentry = {
		length = 3.0,
		rearPart = "Receiver",
		frontPart = "Muzzle",
		profile = { stockX = 80, muzzleX = 1525, topY = 205, bottomY = 690 },
		points = {
			Handle = { x = 700, y = 400 },
			AimPoint = { x = 605, y = 216 },
			Muzzle = { x = 1525, y = 297 },
			RightGrip = { x = 590, y = 500 },
			LeftGrip = { x = 1150, y = 335 },
			Mount_optic = { x = 760, y = 262 },
			Mount_muzzle = { x = 1440, y = 297 },
			Mount_grip = { x = 1150, y = 345 },
			Mount_stock = { x = 360, y = 300 },
			Mount_handguard = { x = 1150, y = 300 },
			Mount_tactical = { x = 1250, y = 300, side = 0.12 },
		},
		sightFront = { x = 1337, y = 214 },
		looks = {
			Receiver = { color = { 34, 35, 37 }, material = "Metal" },
			Magazine = { color = { 44, 45, 47 }, material = "SmoothPlastic" },
			Muzzle = { color = { 40, 40, 42 }, material = "Metal" },
			SightFront = { color = { 28, 28, 30 }, material = "Metal" },
			SightRear = { color = { 28, 28, 30 }, material = "Metal" },
			ChargingHandle = { color = { 28, 28, 30 }, material = "Metal" },
		},
		defaultLook = { color = { 36, 37, 39 }, material = "Metal" },
	},
}

function WeaponArt.get(itemId: string): Rig?
	return rigs[itemId]
end

-- Converts a profile point to offsets from the bounding box centre, in studs:
-- (forward along the barrel, up, right).
function WeaponArt.offset(rig: Rig, point: Point): (number, number, number)
	local p = rig.profile
	local perPixel = rig.length / (p.muzzleX - p.stockX)
	local cx = (p.stockX + p.muzzleX) / 2
	local cy = (p.topY + p.bottomY) / 2
	return (point.x - cx) * perPixel, (cy - point.y) * perPixel, point.side or 0
end

return WeaponArt
