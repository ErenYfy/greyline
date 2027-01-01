--!strict
-- Maps of the outside and inside of torso gear, so one layer can be moved out
-- just far enough to lie on the layers under it.
--
-- A map is one text: a letter per 0.15 stud cell saying how many studs from the
-- middle of the body the gear is there, "." for nothing. The numbers match
-- tools/wear/shapes.py, which writes the maps.
local CODES = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz!#$%&()*+,-/:;<=>?@^_{|}~"
local BASE, STEP = 0.4, 0.02
local CELL = 0.15

-- Gear lies on most of what is under it, not on the highest pocket: a strap that
-- crosses a magazine pouch goes behind it instead of standing off the chest.
local IGNORED = 0.3
-- But when a little more clears nearly all of it, it goes out that far.
-- The straps of a bag may go less far, they would hang in the air.
local NEARLY, LITTLE, STRAPS = 0.05, 0.17, 0.1

local ROWS = { front = 18, back = 18, top = 6 }

export type Face = "front" | "back" | "top"
export type Map = { [number]: number } -- cell index -> studs

local Surface = {}

local heights: { [string]: number } = {}
for i = 1, #CODES do
	heights[string.sub(CODES, i, i)] = BASE + (i - 1) * STEP
end

local decoded: { [string]: Map } = {}

function Surface.read(text: string): Map
	local map = decoded[text]
	if map == nil then
		map = {}
		for i = 1, #text do
			map[i] = heights[string.sub(text, i, i)]
		end
		decoded[text] = map
	end
	return map
end

-- The cell `i` after moving the gear up by `up` studs, nil if it leaves the map.
local function raised(face: Face, i: number, up: number): number?
	if face == "top" then
		return i
	end
	local rows = ROWS[face]
	local row = (i - 1) % rows + math.round(up / CELL)
	return if row < rows then i + math.round(up / CELL) else nil
end

-- How far `inside` has to move out to clear what is already worn.
function Surface.push(face: Face, worn: Map, inside: Map, up: number, straps: boolean?): number
	local gaps = {}
	for i, height in inside do
		local at = raised(face, i, up)
		local under = at and worn[at]
		if under then
			table.insert(gaps, under - height)
		end
	end
	if #gaps == 0 then
		return 0
	end
	table.sort(gaps)
	local most, all = gaps[math.ceil(#gaps * (1 - IGNORED))], gaps[math.ceil(#gaps * (1 - NEARLY))]
	-- Not upwards: on high shoulders it would stand off the whole back.
	local little = if face == "top" then 0 elseif straps then STRAPS else LITTLE
	return math.max(if all - math.max(most, 0) <= little then all else most, 0)
end

-- Adds gear that was moved `out` and `up` to the map of what is worn.
function Surface.add(face: Face, worn: Map, outside: Map, out: number, up: number)
	for i, height in outside do
		local at = raised(face, i, up)
		if at then
			worn[at] = math.max(worn[at] or 0, height + out)
		end
	end
end

return Surface
