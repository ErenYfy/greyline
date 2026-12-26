--!strict
-- Empty cases, in the real size of each round (millimetres here).
export type Case = {
	long: number, -- studs
	wide: number,
	hull: boolean, -- a shotgun shell: plastic with a brass foot
	steel: boolean, -- lacquered steel instead of brass
}

local Cases = {}

local SIZES: { [string]: { number } } = {
	["9x18"] = { 18, 9.9 },
	["9x19"] = { 19, 9.9 },
	["9x21"] = { 21, 9.9 },
	["45"] = { 23, 12 },
	["46"] = { 30, 8 },
	["57"] = { 29, 8 },
	["357"] = { 33, 9.6 },
	["50ae"] = { 33, 13.9 },
	["545"] = { 39, 10 },
	["556"] = { 45, 9.6 },
	["300"] = { 35, 9.6 },
	["762x39"] = { 39, 11.3 },
	["65"] = { 49, 12 },
	["762x51"] = { 51, 12 },
	["762x54"] = { 54, 12.4 },
	["9x39"] = { 39, 11.3 },
	["300wm"] = { 67, 13 },
	["338"] = { 70, 14.9 },
	["50"] = { 99, 20.4 },
	["12"] = { 65, 20.5 },
}
local STEEL = { ["545"] = true, ["762x39"] = true, ["762x54"] = true, ["9x39"] = true, ["9x18"] = true }
local STUDS = 3.57 / 1000

function Cases.of(caliber: string): Case
	local size = assert(SIZES[caliber], `no case for {caliber}`)
	return {
		long = size[1] * STUDS,
		wide = size[2] * STUDS,
		hull = caliber == "12",
		steel = STEEL[caliber] == true,
	}
end

-- Studs per second out of the port: to the right, up and ahead,
-- away from the eye. A bigger case is
-- thrown about as far, only lazier.
function Cases.throw(case: Case, a: number, b: number, c: number): (Vector3, number)
	local slow = math.clamp(0.16 / case.long, 0.7, 1.25)
	local way = Vector3.new(9 + a * 3, 5 + b * 3, -5 - c * 4) * slow
	return way, 34 * slow
end

return Cases
