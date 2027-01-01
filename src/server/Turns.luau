--!strict
-- Work that comes round for every player a few times a second. Each frame does a
-- few of them, so a full server never does all of it in the same frame.
local RunService = game:GetService("RunService")

local Turns = {}

-- Everybody on the list gets a turn about every so many seconds. `passed`: how
-- long ago their last one was.
function Turns.every<T>(seconds: number, list: () -> { T }, run: (one: T, passed: number) -> ())
	local last: { [any]: number } = {}
	setmetatable(last :: any, { __mode = "k" })
	local clock, due, at = 0, 0, 0
	RunService.Heartbeat:Connect(function(dt)
		clock += dt
		local all = list()
		due = math.min(due + dt * #all / seconds, #all) -- after a pause once each is enough
		while due >= 1 do
			due -= 1
			at = at % #all + 1
			local one = all[at]
			local before = last[one] or clock - seconds
			last[one] = clock
			run(one, clock - before)
		end
	end)
end

return Turns
