--!strict
-- The war goes on somewhere else: shelling behind the hills, a flare over the
-- army's line, a helicopter nobody meets, lorries, a siren in the next town.
-- Nothing of it is ever near, and nothing sounds like a gun in the raid.
--
-- It all comes out of the clock that every client has in common, so everybody
-- hears and sees the same and the server does nothing at all for it.
export type Kind = "shelling" | "flare" | "heli" | "truck" | "siren"
export type Happening = {
	kind: Kind,
	at: number, -- seconds into its slot
	turn: number, -- degrees: 0 is towards -Z, 90 towards +X
	to: number, -- where it goes, for what moves; else the same as `turn`
	roll: number, -- 0 to 1, which take
	rounds: { Round }, -- only for shelling
}
export type Round = { at: number, turn: number, far: number, roll: number } -- `far`: seconds its sound takes

local Afar = {}

Afar.SLOT = 100 -- seconds; at most one thing happens in each

-- Hills stand west and north-west of Halvard. The army's fence runs along the
-- north, its gate is in the east. South and east the road goes down: all quiet.
local HILLS = { 268, 312 }
local WIDE = 16 -- degrees to both sides
local LINE, ALONG = 12, 22
local GATE, TURNS = 84, 24
local NEXT_TOWN = 120

-- How many slots in a hundred bring what. The rest stay quiet.
local CHANCES: { { kind: Kind, share: number } } = {
	{ kind = "shelling", share = 34 },
	{ kind = "flare", share = 20 }, -- only in the dark, so it is less
	{ kind = "heli", share = 9 },
	{ kind = "truck", share = 7 },
	{ kind = "siren", share = 4 },
}

-- 0 to 1, the same on every machine for the same numbers.
function Afar.roll(slot: number, which: number): number
	local x = (slot % 99991) * 7919 + which * 104729 + 1
	for _ = 1, 3 do
		x = (bit32.bxor(x, bit32.rshift(x, 15)) * 48271) % 2147483647
	end
	return x / 2147483647
end

local function shelling(slot: number, turn: number): { Round }
	local rounds: { Round } = {}
	local at = 0
	local far = 4.5 + 4 * Afar.roll(slot, 20) -- the whole battery stands in one place
	for i = 1, 2 + math.floor(Afar.roll(slot, 21) * 4) do
		table.insert(rounds, {
			at = at,
			turn = turn + (Afar.roll(slot, 30 + i) - 0.5) * 9,
			far = far + Afar.roll(slot, 40 + i) * 0.7,
			roll = Afar.roll(slot, 50 + i),
		})
		at += 3 + 6 * Afar.roll(slot, 60 + i) -- never so close together that the sky flickers
	end
	return rounds
end

-- What happens in this slot (the clock divided by SLOT), if anything.
function Afar.happening(slot: number, dark: boolean): Happening?
	local left = Afar.roll(slot, 1) * 100
	for _, chance in CHANCES do
		left -= chance.share
		if left < 0 then
			local kind = chance.kind
			if kind == "flare" and not dark then
				return nil
			end
			local side = Afar.roll(slot, 2) * 2 - 1
			local turn = NEXT_TOWN
			local to = turn
			if kind == "shelling" or kind == "heli" then
				turn = HILLS[1 + math.floor(Afar.roll(slot, 3) * #HILLS)] + side * WIDE
				to = turn
				if kind == "heli" then
					to = turn + (if side > 0 then -70 else 70)
				end
			elseif kind == "flare" then
				turn = LINE + side * ALONG
				to = turn + 3 -- the wind takes it along
			elseif kind == "truck" then
				turn, to = GATE - side * TURNS, GATE + side * TURNS
			end
			return {
				kind = kind,
				at = 5 + 35 * Afar.roll(slot, 4),
				turn = turn,
				to = to,
				roll = Afar.roll(slot, 5),
				rounds = if kind == "shelling" then shelling(slot, turn) else {},
			}
		end
	end
	return nil
end

-- Seconds from its beginning until nothing of it is left. Shorter than a slot.
Afar.LASTS = { shelling = 58, flare = 34, heli = 38, truck = 25, siren = 23 } :: { [Kind]: number }

-- A unit vector that way, `high` up (0 is level).
function Afar.way(turn: number, high: number): Vector3
	local angle = math.rad(turn)
	return Vector3.new(math.sin(angle), high, -math.cos(angle)).Unit
end

local RISES, FADES = 0.3, 1.5 -- seconds

-- How strong the glow of one round is, `since` seconds after it: up softly once
-- and away again slowly, 0 to 1. Seen through the mist it has no edge.
function Afar.glow(since: number): number
	if since <= 0 or since >= RISES + FADES then
		return 0
	elseif since < RISES then
		return math.sin(since / RISES * math.pi / 2)
	end
	local left = 1 - (since - RISES) / FADES
	return left * left
end

local CLIMB, BURNS = 2.6, 27 -- seconds
Afar.POP = CLIMB

-- A flare on a parachute: how high it stands (1 is as high as it gets) and how
-- bright it is, both 0 to 1. It burns evenly and goes out once.
function Afar.flare(since: number): (number, number)
	if since < CLIMB then
		local share = math.max(0, since) / CLIMB
		return 0.15 + 0.85 * (1 - (1 - share) ^ 2), 0
	end
	local burnt = since - CLIMB
	local high = 1 - 0.62 * math.min(1, burnt / BURNS)
	local bright = math.clamp(burnt / 0.8, 0, 1) * math.clamp((BURNS - burnt) / 4, 0, 1)
	return high, bright
end

-- Loose sheet metal in the wind: a short look at the clock every few seconds,
-- and in which place it moves then, if in any.
Afar.GUST = 13 -- seconds
local STILL = 0.12 -- so little wind moves nothing

function Afar.gust(slot: number, wind: number, places: number): (number?, number)
	if places == 0 or wind < STILL then
		return nil, 0
	end
	local moved = Afar.roll(slot, 7) < 0.12 + 0.5 * math.min(1, wind)
	if not moved then
		return nil, 0
	end
	return 1 + math.floor(Afar.roll(slot, 8) * places), Afar.roll(slot, 9)
end

return Afar
