--!strict
-- What on the map breaks: the panes of windows and the lamps. Window models are
-- called window_<style>_<width>x<height>, each with a twin ending in _broken.
-- Bullets are meant to fly through panes, so rays don't hit them; whether one
-- was hit is worked out here.
local Props = require("./Props")

local Fragile = {}

export type Pane = { at: CFrame, wide: number, high: number } -- `at` is its lower edge

-- Models with a lamp of the map in or on them.
Fragile.LAMPS = {
	bay_lamp = true,
	bridge_lamp = true,
	canopy_light = true,
	ceiling_light = true,
	flood_mast = true,
	lamp_post = true,
	search_light = true,
	street_lamp = true,
	wall_lamp = true,
} :: { [string]: boolean }

Fragile.SHOT = 4.5 -- studs from the light within which hitting the lamp puts it out

local HOUSED = 3 -- studs a light may be from its lamp

-- Its size in studs, or nil when the model isn't a whole window.
function Fragile.window(id: string): (number?, number?)
	local wide, high = string.match(id, "^window_%a+_(%d+)x(%d+)$")
	return tonumber(wide), tonumber(high)
end

-- The pane of a sheet of glass that is a plain box, thin along X or Z.
function Fragile.sheet(size: Vector3, at: CFrame): Pane
	local lower = at * CFrame.new(0, -size.Y / 2, 0)
	if size.X < size.Z then
		return { at = lower * CFrame.Angles(0, math.pi / 2, 0), wide = size.Z, high = size.Y }
	end
	return { at = lower, wide = size.X, high = size.Y }
end

-- The pane of anything on the map that is tagged "Window".
function Fragile.pane(thing: Instance): Pane?
	if thing:IsA("BasePart") then
		return Fragile.sheet(thing.Size, thing.CFrame)
	elseif thing:IsA("Model") then
		local wide, high = Fragile.window(thing.Name)
		return if wide and high then { at = thing:GetPivot(), wide = wide, high = high } else nil
	end
	return nil
end

function Fragile.broken(id: string): string
	return `{id}_broken`
end

-- Where a line goes through a pane, as a share of its length, or nil.
function Fragile.crossing(pane: Pane, from: Vector3, to: Vector3): number?
	local a, b = pane.at:PointToObjectSpace(from), pane.at:PointToObjectSpace(to)
	if a.Z * b.Z > 0 or a.Z == b.Z then
		return nil
	end
	local share = a.Z / (a.Z - b.Z)
	local x, y = a.X + (b.X - a.X) * share, a.Y + (b.Y - a.Y) * share
	return if math.abs(x) <= pane.wide / 2 and y >= 0 and y <= pane.high then share else nil
end

-- How far a place is from a lamp's model, or nil when it isn't in that one.
function Fragile.housed(id: string, model: CFrame, light: Vector3): number?
	local prop = Props[id]
	if not Fragile.LAMPS[id] or prop == nil then
		return nil
	end
	local at = model:PointToObjectSpace(light)
	local near = Vector3.new(
		math.clamp(at.X, prop.low[1], prop.high[1]),
		math.clamp(at.Y, prop.low[2], prop.high[2]),
		math.clamp(at.Z, prop.low[3], prop.high[3])
	)
	local away = (at - near).Magnitude
	return if away <= HOUSED then away else nil
end

return Fragile
