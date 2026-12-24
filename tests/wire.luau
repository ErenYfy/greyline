--!strict
-- What Roblox does to values on their way: messages and saves lose what stands
-- after a gap in a list, and names next to a list. Attributes take no tables.
-- The pretend server checks everything it sends and saves with this.
local wire = {}

local PLAIN: { [string]: boolean } = { ["nil"] = true, boolean = true, number = true, string = true }

-- Nil when the value arrives as it was sent, else what goes wrong and where.
-- `saved` is for the data store, which knows no engine types and no NaN.
function wire.problem(value: any, where: string, saved: boolean?, above: { [any]: boolean }?): string?
	if type(value) ~= "table" then
		if PLAIN[type(value)] then
			if saved and type(value) == "number" and (value ~= value or math.abs(value) == math.huge) then
				return `{where} is {value}`
			elseif saved and type(value) == "string" and utf8.len(value) == nil then
				return `{where} is no proper text`
			end
			return nil
		elseif type(value) == "function" or type(value) == "thread" or saved then
			return `{where} is a {typeof(value)}`
		end
		return nil
	elseif value.IsA then
		return if saved then `{where} is an instance` else nil
	elseif getmetatable(value) then
		return `{where} has a metatable`
	end
	local around: { [any]: boolean } = above or {}
	if around[value] then
		return `{where} holds itself`
	end
	around[value] = true
	local numbers, names = 0, 0
	for key, inner in value do
		if type(key) == "number" then
			numbers += 1
		elseif type(key) == "string" then
			names += 1
		else
			return `{where} has a {typeof(key)} as a key`
		end
		local problem = wire.problem(inner, `{where}.{key}`, saved, around)
		if problem then
			return problem
		end
	end
	around[value] = nil
	if numbers > 0 and names > 0 then
		return `{where} has both numbers and names as keys`
	elseif numbers ~= #value then
		return `{where} is a list with gaps`
	end
	for i = 1, numbers do
		if value[i] == nil then
			return `{where} is a list with gaps`
		end
	end
	return nil
end

function wire.check(value: any, where: string, saved: boolean?)
	local problem = wire.problem(value, where, saved)
	if problem then
		error(problem, 2)
	end
end

return wire
