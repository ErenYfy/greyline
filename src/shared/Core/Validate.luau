--!strict
-- Checks on everything a client sends. A remote argument is never used before
-- it passed one of these.
local Validate = {}

function Validate.number(value: unknown, min: number, max: number): boolean
	if type(value) ~= "number" then
		return false
	end
	local n = value :: number
	return n == n and n >= min and n <= max
end

function Validate.integer(value: unknown, min: number, max: number): boolean
	return Validate.number(value, min, max) and (value :: number) % 1 == 0
end

function Validate.string(value: unknown, maxLength: number): boolean
	return type(value) == "string" and #(value :: string) <= maxLength
end

local function isVector(value: unknown): boolean
	return typeof(value) == "Vector3"
end

-- A finite position no further than `reach` from `near`.
function Validate.position(value: unknown, near: Vector3, reach: number): boolean
	if not isVector(value) then
		return false
	end
	local distance = ((value :: Vector3) - near).Magnitude
	return distance == distance and distance <= reach
end

-- A direction of length 1.
function Validate.direction(value: unknown): boolean
	if not isVector(value) then
		return false
	end
	local length = (value :: Vector3).Magnitude
	return length == length and math.abs(length - 1) < 0.01
end

return Validate
