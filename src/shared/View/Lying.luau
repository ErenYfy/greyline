--!strict
-- How a thing lies on the ground or on a shelf: on its flattest side, its middle
-- over the spot. Models are laid out as they are held or worn, so guns lie on
-- their side and vests on their back.
local Lying = {}

export type Box = { at: CFrame, size: Vector3 }

-- Below this share of its height a thing would fall over. Bottles stand.
local FALLS = 0.25

-- How big all of it is, along the axes: its lowest and its highest corner.
local function bounds(boxes: { Box }): (Vector3, Vector3)
	local low, high = Vector3.one * math.huge, Vector3.one * -math.huge
	for _, box in boxes do
		local at, half = box.at, box.size / 2
		local x, y, z = at.RightVector * half.X, at.UpVector * half.Y, at.LookVector * half.Z
		local reach = Vector3.new(
			math.abs(x.X) + math.abs(y.X) + math.abs(z.X),
			math.abs(x.Y) + math.abs(y.Y) + math.abs(z.Y),
			math.abs(x.Z) + math.abs(y.Z) + math.abs(z.Z)
		)
		low = low:Min(at.Position - reach) :: Vector3
		high = high:Max(at.Position + reach) :: Vector3
	end
	return low, high
end

-- Rounds without a box are a handful: where each of them is, from one of this size.
function Lying.few(size: Vector3): { CFrame }
	local list: { CFrame } = {}
	for i, turn in { 0, 0.07, -0.1, 0.05, 0.6 } do
		local x = if i < 5 then (i - 2) * 1.5 else -3.6
		list[i] = CFrame.new(x * size.X, 0, math.sin(i * 7) * 0.2 * size.Z) * CFrame.Angles(0, turn, 0)
	end
	return list
end

-- What to put before each box, as seen from the spot it lies on, and how big all
-- of it is then. `stands` is for
-- things that are made to stand.
function Lying.solve(boxes: { Box }, stands: boolean): (CFrame, Vector3)
	local low, high = bounds(boxes)
	local size = high - low
	local flat = math.min(size.X, size.Z)
	local turn = CFrame.identity
	if flat < size.Y * (if stands then FALLS else 1) then
		turn = if size.X <= size.Z then CFrame.Angles(0, 0, math.pi / 2) else CFrame.Angles(math.pi / 2, 0, 0)
	end
	local turned: { Box } = {}
	for i, box in boxes do
		turned[i] = { at = turn * box.at, size = box.size }
	end
	low, high = bounds(turned)
	local middle = (low + high) / 2
	return CFrame.new(-middle.X, -low.Y, -middle.Z) * turn, high - low
end

local STEEP = 0.8 -- how much a thing that touches with both ends can be tilted, 1 is 45 degrees
local EVEN = 0.6 -- studs the middle may be off the line between the ends, about a step
local SMALL = 0.9 -- what is shorter than this lies as the floor under its middle does

-- What people walk on over a stairs is a smooth ramp; the steps one sees stand out of it. The ramp can say
-- how far, in its attribute Treads: numbers from its one end to the other along X.
-- `share` is where along it, 0 to 1. Returns how far they stand out there.
local read: { [string]: { number } } = {}
function Lying.tread(treads: string, share: number): number
	local list = read[treads]
	if list == nil then
		list = {}
		for i, each in string.split(treads, ",") do
			list[i] = tonumber(each) or 0
		end
		read[treads] = list
	end
	return list[math.clamp(math.ceil(share * #list), 1, #list)]
end

-- Gravel, high turf and heaps stand out of the flat pieces of ground people walk on. Such a
-- piece can say how far, in its attribute Rises: "5:0012..." is five places along X, and
-- for each of them one digit per place along Z, 0 to f. `x` and `z` are where on it, 0 to 1.
local RISE = 0.06 -- studs for every one of them
function Lying.rise(rises: string, x: number, z: number): number
	local many, digits = string.match(rises, "^(%d+):(%x+)$")
	local wide = tonumber(many) or 0
	local deep = if digits and wide > 0 then #digits // wide else 0
	if digits == nil or deep == 0 then
		return 0
	end
	local i = math.clamp(math.floor(x * wide), 0, wide - 1) * deep
		+ math.clamp(math.floor(z * deep), 0, deep - 1)
		+ 1
	return (tonumber(string.sub(digits, i, i), 16) or 0) * RISE
end

-- Lays something on the ground. `at` is a point of the floor and how it's turned, `size` how big it is
-- then. `height` gives the floor at another point, nil over a hole, and how far a step stands out of it there.
-- It rests on what is highest under it: a rifle across two steps leans on both edges.
function Lying.rest(
	at: CFrame,
	size: Vector3,
	normal: Vector3,
	height: (at: Vector3) -> (number?, number?)
): CFrame
	local spot = at.Position
	local right, back = at.RightVector, -at.LookVector
	local _, stands = height(spot)
	local function tilt(along: Vector3, length: number): number?
		if length < SMALL then
			return nil
		end
		local half = along * length * 0.45
		local one, other = height(spot + half), height(spot - half)
		if one == nil or other == nil then
			return nil -- over an edge: it lies on what is there
		end
		local slope = (one - other) / (length * 0.9)
		local middle = (one + other) / 2 - spot.Y
		return if math.abs(slope) <= STEEP and math.abs(middle) <= EVEN then slope else nil
	end
	-- Without two ends to rest on it follows the floor in the middle. A step is level.
	local function lean(along: Vector3): number
		return if stands then 0 else -normal:Dot(along) / math.max(normal.Y, 0.3)
	end
	local x, z = tilt(right, size.X) or lean(right), tilt(back, size.Z) or lean(back)
	local up = Vector3.new(0, 1, 0) - right * x - back * z
	local lift = 0
	local many = if stands then math.clamp(math.ceil(size.X / 0.25), 2, 16) else 4
	local deep = if stands then math.clamp(math.ceil(size.Z / 0.25), 2, 8) else 2
	for i = 0, many do
		for k = 0, deep do
			local a, b = size.X * 0.9 * (i / many - 0.5), size.Z * 0.9 * (k / deep - 0.5)
			local ground, step = height(spot + right * a + back * b)
			if ground then
				local over = ground - (spot.Y + a * x + b * z)
				if over < EVEN * 1.5 then -- more is a wall or a crate beside it
					lift = math.max(lift, over + (step or 0))
				end
			end
		end
	end
	local long = (right + Vector3.new(0, x, 0)).Unit
	return CFrame.fromMatrix(spot + Vector3.new(0, lift, 0), long, up.Unit)
end

local HOP = 0.14 -- studs
local PULL = 80 -- studs per second squared, a little less than the world's so that it can be seen
Lying.LANDS = 0.72 -- share of the time until it touches the ground
Lying.HELD = CFrame.Angles(0.8, 0.3, 0.35) -- how it hangs in the hand, against how it lies

-- Seconds for falling this far, with the hop.
function Lying.lasts(height: number): number
	return math.sqrt(2 * math.max(height, 1) / PULL) / Lying.LANDS
end

-- How a thing falls out of a hand: `share` of the time from `hand` to where it comes to lie, 0 to 1.
-- It tips over on the way and hops once.
function Lying.fall(hand: CFrame, on: CFrame, share: number): CFrame
	if share >= 1 then
		return on
	end
	local down = math.min(1, share / Lying.LANDS)
	local across = on.Position - hand.Position
	local after = math.max(0, share - Lying.LANDS) / (1 - Lying.LANDS)
	local turn = hand.Rotation:Lerp(on.Rotation, down)
	local rock = CFrame.Angles(math.sin(after * math.pi) * 0.07, 0, 0)
	return turn * rock
		+ hand.Position
		+ Vector3.new(across.X * down, across.Y * down * down, across.Z * down)
		+ Vector3.new(0, math.sin(after * math.pi) * HOP, 0)
end

return Lying
