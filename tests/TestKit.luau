--!strict
-- Tiny test helper for Lune. Each spec returns a list of named test functions.

export type Test = { name: string, run: () -> () }

local TestKit = {}

function TestKit.eq(actual: any, expected: any, label: string?)
	if actual ~= expected then
		error(`{label or "value"}: expected {tostring(expected)}, got {tostring(actual)}`, 2)
	end
end

function TestKit.truthy(v: any, label: string?)
	if not v then
		error(`{label or "value"} should be truthy`, 2)
	end
end

function TestKit.falsy(v: any, label: string?)
	if v then
		error(`{label or "value"} should be falsy`, 2)
	end
end

return TestKit
