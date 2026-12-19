--!strict
-- The one place that converts between Roblox Vector3/CFrame and the vector
-- representation Shared/Projectile uses. Projectile is a pure module tested
-- under Lune, so it may take plain { x, y, z } tables instead of Vector3.
-- If it takes Vector3 after all, set USE_TABLES to false: nothing else changes.

local USE_TABLES = true

export type Box = { position: any, right: any, up: any, look: any }

local Vec = {}

-- Vector3 -> Projectile's representation.
function Vec.to(v: Vector3): any
	if USE_TABLES then
		return { x = v.X, y = v.Y, z = v.Z }
	end
	return v
end

-- Projectile's representation -> Vector3 (accepts either form).
function Vec.from(v: any): Vector3
	if typeof(v) == "Vector3" then
		return v :: Vector3
	end
	return Vector3.new(v.x, v.y, v.z)
end

-- An oriented box (Projectile.segmentHitsBox's `box`): centre and unit axes.
function Vec.box(cframe: CFrame): Box
	return {
		position = Vec.to(cframe.Position),
		right = Vec.to(cframe.RightVector),
		up = Vec.to(cframe.UpVector),
		look = Vec.to(cframe.LookVector),
	}
end

return table.freeze(Vec)
