--!strict
-- Short calls to your own squad: a word and a marker in the world. How long
-- they stay and where on the screen they go.
export type Kind = "enemy" | "help" | "come" | "loot" | "look"
export type Call = { kind: Kind, who: number, position: Vector3, at: number }

local Calls = {}

Calls.HAND = 8 -- studs: near enough to hand something over
Calls.REACH = 1200 -- studs, as far as anyone can point
Calls.STAYS = { enemy = 6, help = 15, come = 10, loot = 12, look = 8 } :: { [Kind]: number }
Calls.WORDS = {
	enemy = "Enemy",
	help = "Needs help",
	come = "Come to me",
	loot = "Loot here",
	look = "Look here",
} :: { [Kind]: string }

local MOST = 6 -- markers at once
local EDGE = 70 -- pixels kept free at the sides
local METRE = 3.57 -- studs

function Calls.known(kind: unknown): boolean
	return type(kind) == "string" and Calls.STAYS[kind :: Kind] ~= nil
end

-- These two are about the one who calls, so they stand on that person.
function Calls.onSelf(kind: Kind): boolean
	return kind == "help" or kind == "come"
end

-- Adds a call. A new one of the same kind by the same person takes the place of the old one.
function Calls.add(list: { Call }, call: Call)
	for i = #list, 1, -1 do
		if list[i].who == call.who and list[i].kind == call.kind then
			table.remove(list, i)
		end
	end
	table.insert(list, call)
	while #list > MOST do
		table.remove(list, 1)
	end
end

function Calls.pass(list: { Call }, now: number)
	for i = #list, 1, -1 do
		if now - list[i].at > Calls.STAYS[list[i].kind] then
			table.remove(list, i)
		end
	end
end

-- Without a name it's your own.
function Calls.words(call: Call, name: string?): string
	local word = Calls.WORDS[call.kind]
	return if name then `{name}: {word}` else word
end

-- Metres for so many studs.
function Calls.far(studs: number): number
	return math.floor(studs / METRE + 0.5)
end

-- Where on the screen the marker goes. `at` is the point seen from the camera
-- (looking along -Z), `fov` the view from top to bottom in degrees. Points out
-- of view wait at the edge of the screen, on the side to turn to.
function Calls.place(at: Vector3, fov: number, width: number, height: number): (number, number, boolean)
	local half = math.tan(math.rad(fov) / 2)
	local depth = math.max(math.abs(at.Z), 0.01)
	local x = at.X / depth / half * height / 2
	local y = -at.Y / depth / half * height / 2
	local w, h = width / 2 - EDGE, height / 2 - EDGE
	local seen = at.Z < 0 and math.abs(x) <= w and math.abs(y) <= h
	if not seen then
		if at.Z >= 0 then
			-- Behind: always out at the side, never through the middle.
			x = (if x >= 0 then 1 else -1) * w
			y = math.clamp(y, -h, h)
		else
			local over = math.max(math.abs(x) / w, math.abs(y) / h)
			x, y = x / over, y / over
		end
	end
	return width / 2 + x, height / 2 + y, seen
end

return Calls
