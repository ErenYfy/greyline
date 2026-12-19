--!strict
-- Argument checks for data arriving from clients. Every remote handler runs
-- its arguments through these before touching game state. Pure module.

local Validate = {}

function Validate.string(v: unknown, maxLength: number): string?
	if type(v) ~= "string" or #v == 0 or #v > maxLength then
		return nil
	end
	if not utf8.len(v) then
		return nil
	end
	return v
end

function Validate.integer(v: unknown, min: number, max: number): number?
	if type(v) ~= "number" or v ~= v or v % 1 ~= 0 or v < min or v > max then
		return nil
	end
	return v
end

function Validate.number(v: unknown, min: number, max: number): number?
	if type(v) ~= "number" or v ~= v or v < min or v > max then
		return nil
	end
	return v
end

function Validate.boolean(v: unknown): boolean?
	if type(v) ~= "boolean" then
		return nil
	end
	return v
end

-- Picks one of a fixed set of strings.
function Validate.oneOf(v: unknown, allowed: { string }): string?
	if type(v) ~= "string" then
		return nil
	end
	if table.find(allowed, v) then
		return v
	end
	return nil
end

-- A finite Vector3 (rejects NaN and infinity, which break raycasts).
function Validate.vector(v: unknown, maxMagnitude: number): Vector3?
	if typeof(v) ~= "Vector3" then
		return nil
	end
	local vec = v :: Vector3
	for _, c in { vec.X, vec.Y, vec.Z } do
		if c ~= c or c == math.huge or c == -math.huge then
			return nil
		end
	end
	if vec.Magnitude > maxMagnitude then
		return nil
	end
	return vec
end

return table.freeze(Validate)
