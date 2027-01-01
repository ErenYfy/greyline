--!strict
-- What lives and moves in the new town by itself: where crows sit
-- (shared/Crows) and where loose sheet metal rattles in the wind (shared/Afar).
-- In studs of the railway station's part, like most of Map/Marks.
local Here = require("./Here")

local Alive = {}

local TOWN = "station"

-- x, y, z of each crow and which way it looks, in degrees: 0 is towards -Z, 90
-- towards +X. Measured on the town by the map's own script, 16 studs or more from
-- every way out and 26 from every start.
local FLOCKS: { { { number } } } = {
	{ -- station canopy
		{ 8.16, 11.11, -57.35, 76 },
		{ 2.51, 11.06, -57.89, 41 },
		{ 5.66, 11.14, -57.08, 48 },
		{ 16, 11.08, -57.63, 10 },
		{ -2.37, 11.11, -57.39, 25 },
	},
	{ -- goods wagon roof
		{ 53.65, 9.03, -81.93, -69 },
		{ 56.2, 9.26, -79.57, -95 },
		{ 49.45, 9.3, -80.05, -173 },
		{ 45.05, 9.18, -81.31, -177 },
	},
	{ -- signal box roof
		{ -62.42, 27, -53.59, -141 },
		{ -63.28, 25.38, -52.52, -65 },
		{ -61.61, 25.4, -52.52, -149 },
	},
	{ -- miners' memorial wheel
		{ -34.02, 14.06, 6.94, -72 },
		{ -32.46, 13.84, 7.18, -35 },
	},
	{ -- wrecked tank
		{ 11.76, 3.92, 245.82, -7 },
		{ 9.61, 3.79, 244.65, 11 },
		{ 6.28, 3.81, 245.63, -34 },
		{ 2.67, 3.76, 245.89, 13 },
	},
	{ -- wrecked APC
		{ 278.84, -5.94, 33.17, 118 },
		{ 270.84, -6.17, 32.93, -177 },
		{ 285.23, -6.75, 35.14, -149 },
		{ 287.34, -6.22, 37.97, 174 },
	},
	{ -- post office roof
		{ -11.85, 34.9, 118.82, 3 },
		{ -12.59, 33.28, 120.48, -8 },
		{ -10.66, 33.6, 119.88, 10 },
		{ -12.27, 31.12, 129.4, -119 },
	},
	{ -- flats roof edge
		{ 308.52, 36.45, -5.99, 128 },
		{ 313.61, 36.34, -5.71, -12 },
		{ 320.78, 36.28, -5.57, 37 },
		{ 305.07, 36.44, -5.93, 167 },
		{ 301.89, 36.3, -5.56, 68 },
	},
	{ -- rubbish by the flats
		{ 360.44, -10.15, -41.93, 31 },
		{ 361.51, -10.17, -40.4, -17 },
		{ 360.03, -10.15, -45.84, 9 },
		{ 366.95, -10.15, -41.08, -64 },
	},
	{ -- dung heap in the field
		{ 251.99, -8.07, -72.56, 25 },
		{ 251.46, -7.94, -69.58, -9 },
		{ 251.96, -8.07, -74.16, 1 },
		{ 251.98, -8.07, -71.23, -23 },
		{ 248.52, -8.48, -74.43, -43 },
	},
	{ -- coal yard fence
		{ -62.23, 8.71, -23.26, -161 },
		{ -63.28, 8.94, -14.21, -137 },
		{ -63.77, 8.88, -23.07, -126 },
	},
	{ -- bare tree in the gardens
		{ 181.58, 9.59, -35.2, 123 },
		{ 177.44, 10, -35.24, -148 },
		{ 182.54, 9.73, -39.33, 151 },
		{ 179.44, 9.08, -36.82, 99 },
	},
	{ -- shelled house
		{ 47.03, 19, -8.84, 23 },
		{ 52.32, 19.07, -2.8, 64 },
		{ 52.94, 18.69, -6.37, 53 },
	},
	{ -- house behind the south fence
		{ 39.76, 18.22, 302.83, 88 },
		{ 39.8, 18.24, 304.9, 131 },
		{ 39.74, 18.18, 300.16, -110 },
		{ 39.62, 17.93, 306.51, -174 },
	},
}

local SHEETS = {
	Vector3.new(-60, -3, 336), -- roof of the smugglers' shed
	Vector3.new(64, 5, 206), -- tin shed by the washing lines
	Vector3.new(-74, 7, 93), -- tin shed in the west yards
}

-- Where each crow of each flock sits now, if the map has that part.
function Alive.flocks(): { { CFrame } }
	local flocks: { { CFrame } } = {}
	if not Here.has(TOWN) then
		return flocks
	end
	for _, flock in FLOCKS do
		local now: { CFrame } = {}
		for _, one in flock do
			local at = CFrame.new(one[1], one[2], one[3]) * CFrame.Angles(0, -math.rad(one[4]), 0)
			table.insert(now, Here.at(TOWN) * at)
		end
		table.insert(flocks, now)
	end
	return flocks
end

function Alive.sheets(): { Vector3 }
	local now: { Vector3 } = {}
	for _, at in if Here.has(TOWN) then SHEETS else {} do
		table.insert(now, Here.at(TOWN) * at)
	end
	return now
end

return Alive
