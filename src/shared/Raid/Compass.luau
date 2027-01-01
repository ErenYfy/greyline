--!strict
-- The strip at the top that says where you look, and where your squad is.
local Sheet = require("../Menu/Sheet")
local Style = require("../Menu/Style")

export type View = {
	width: number,
	look: number, -- degrees, 0 is north and 90 east
	squad: { number }, -- which way each squad mate is
	night: number?, -- how dark it is, 0 to 1
}

local Compass = {}

local WIDE = 440 -- pixels
local SPAN = 120 -- degrees across the strip
local TOP = 16
local TICK = 15 -- degrees between two marks
local SQUAD = { 134, 178, 128 } -- like the names above them
local WINDS: { [number]: string } =
	{ [0] = "N", [45] = "NE", [90] = "E", [135] = "SE", [180] = "S", [225] = "SW", [270] = "W", [315] = "NW" }

-- Which way something is, 0 to 360. North on the map is -Z.
function Compass.bearing(way: Vector3): number
	return math.deg(math.atan2(way.X, -way.Z)) % 360
end

-- The same in letters, like "NE".
function Compass.wind(bearing: number): string
	return WINDS[math.round(bearing / 45) * 45 % 360]
end

-- How far right of the middle, -180 to 180 degrees.
function Compass.off(look: number, bearing: number): number
	return (bearing - look + 180) % 360 - 180
end

function Compass.solve(view: View): Sheet.Sheet
	local sheet: Sheet.Sheet = {}
	local middle = view.width / 2
	local function at(bearing: number): number?
		local off = Compass.off(view.look, bearing)
		return if math.abs(off) <= SPAN / 2 then middle + off / SPAN * WIDE else nil
	end
	-- Soft to both sides, so it doesn't cover the view.
	Sheet.box(sheet, middle - WIDE / 2, TOP, WIDE, 30, Style.back, 0.45)
	for bearing = 0, 360 - TICK, TICK do
		local x = at(bearing)
		if x then
			local wind = WINDS[bearing]
			if wind then
				local main = #wind == 1
				Sheet.text(sheet, x - 20, if main then TOP + 3 else TOP + 5, 40, wind, {
					size = if main then 16 else 13,
					bold = main,
					align = "middle",
					colour = Style.text,
				})
			else
				Sheet.box(sheet, x, TOP + 9, 1, 8, Style.text)
			end
		end
	end
	for _, bearing in view.squad do
		-- Someone outside the strip waits at its edge.
		local off = math.clamp(Compass.off(view.look, bearing), -SPAN / 2, SPAN / 2)
		Sheet.box(sheet, middle + off / SPAN * WIDE - 3, TOP + 24, 6, 6, SQUAD)
		sheet[#sheet].round = 3
	end
	Sheet.box(sheet, middle - 1, TOP + 30, 2, 6, Style.accent)
	Sheet.dim(sheet, 1 - 0.3 * (view.night or 0)) -- like everything else, see HudLayout.NIGHT
	return sheet
end

return Compass
