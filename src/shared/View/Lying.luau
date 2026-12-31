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

return Lying
