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

return table.freeze(Validate)
