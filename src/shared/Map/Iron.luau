--!strict
-- A piece of rail on two chains, as mines had them to call a shift. What it is
-- made of, from the middle of the rail, and how it swings after a blow.
export type Piece = { size: Vector3, at: Vector3, colour: Color3, metal: string }

local Iron = {}

local LONG = 2.7
local HALF = Vector3.new(LONG / 2, 0.38, 0.29) -- from its middle to its sides
local RUST, WORN = Color3.fromRGB(74, 58, 48), Color3.fromRGB(138, 134, 128)
local WOOD = Color3.fromRGB(70, 54, 40)
local CHAIN = Color3.fromRGB(58, 54, 50)
local LINK, APART = 0.26, 0.2 -- studs of one link, and from one to the next
local SWING, BEATS, FADE = 0.16, 0.62, 1.1 -- radians, swings a second, and how fast it dies down

-- `up` is how long the chains are.
function Iron.pieces(up: number): { Piece }
	local list: { Piece } = {
		{
			size = Vector3.new(LONG, 0.2, 0.3),
			at = Vector3.new(0, 0.28, 0),
			colour = RUST,
			metal = "CorrodedMetal",
		}, -- head
		{
			size = Vector3.new(LONG, 0.5, 0.09),
			at = Vector3.new(0, 0, 0),
			colour = RUST,
			metal = "CorrodedMetal",
		}, -- web
		{
			size = Vector3.new(LONG, 0.09, 0.58),
			at = Vector3.new(0, -0.28, 0),
			colour = RUST,
			metal = "CorrodedMetal",
		}, -- foot
		-- Bare where the hammer lands.
		{
			size = Vector3.new(0.42, 0.18, 0.31),
			at = Vector3.new(0.1, 0.28, 0),
			colour = WORN,
			metal = "Metal",
		},
	}
	-- What the chains hang from.
	table.insert(list, {
		size = Vector3.new(LONG, 0.3, 0.34),
		at = Vector3.new(0, up, 0),
		colour = WOOD,
		metal = "Wood",
	})
	for _, side in { -1, 1 } do
		local x = side * LONG * 0.38
		for i = 0, math.floor((up - 0.3) / APART) do
			-- Every other link is turned.
			local flat = i % 2 == 0
			table.insert(list, {
				size = Vector3.new(if flat then 0.13 else 0.045, LINK, if flat then 0.045 else 0.13),
				at = Vector3.new(x, 0.42 + i * APART, 0),
				colour = CHAIN,
				metal = "Metal",
			})
		end
	end
	return list
end

-- Whether the way from `from` to `to` meets the rail, or passes it by less than
-- `wide` studs. `at` is its middle.
function Iron.crossed(at: CFrame, from: Vector3, to: Vector3, wide: number): boolean
	local a, b = at:PointToObjectSpace(from), at:PointToObjectSpace(to)
	local way = b - a
	local near: number, far: number = 0, 1
	for _, axis in { "X", "Y", "Z" } do
		local start, step = (a :: any)[axis] :: number, (way :: any)[axis] :: number
		local half = (HALF :: any)[axis] + wide
		if math.abs(step) < 1e-6 then
			if math.abs(start) > half then
				return false
			end
		else
			local one, two = (-half - start) / step, (half - start) / step
			near = math.max(near, math.min(one, two) :: number)
			far = math.min(far, math.max(one, two) :: number)
		end
	end
	return near <= far
end

-- How far it hangs out of line so many seconds after a blow, in radians.
function Iron.swing(since: number): number
	return SWING * math.exp(-since * FADE) * math.sin(since * BEATS * 2 * math.pi)
end

return Iron
