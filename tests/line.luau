--!strict
-- A bad connection for tests/machine: slow, with lost packets and with breaks in
-- which nothing gets through, either way. Messages still all arrive and in order,
-- as Roblox' own do: a lost one holds up those behind it, and after a break they
-- come all at once.
local Line = {}
Line.__index = Line

local AGAIN = 0.25 -- seconds until a lost packet is sent once more, and a round trip

export type Way = "up" | "down"
type Waiting = { at: number, act: () -> () }

-- `slow`: seconds a message takes, each way, from and to. `lost`: share of packets.
-- `breaks`: seconds between two breaks at most, and how long one is, from and to.
function Line.new(
	random: () -> number,
	slow: { number },
	lost: number,
	breaks: { every: number, from: number, to: number }?
): any
	return setmetatable({
		random = random,
		slow = slow,
		lost = lost,
		breaks = breaks,
		queues = { up = {} :: { Waiting }, down = {} :: { Waiting } },
		last = { up = 0, down = 0 },
		down = 0, -- until when nothing gets through
		next = if breaks then breaks.every * random() else math.huge,
		broke = 0, -- how often
	}, Line) :: any
end

function Line.takes(self: any): number
	local slow = self.slow
	local time = slow[1] + (slow[2] - slow[1]) * self.random()
	while self.random() < self.lost do
		time += AGAIN + 2 * slow[1]
	end
	return time
end

-- Something goes off that way at `now`.
function Line.send(self: any, way: Way, now: number, act: () -> ())
	self.last[way] = math.max(self.last[way], math.max(now, self.down) + self:takes())
	table.insert(self.queues[way], { at = self.last[way], act = act })
end

-- Nothing gets through for so long.
function Line.cut(self: any, now: number, seconds: number)
	self.down, self.broke = now + seconds, self.broke + 1
	for way, queue in self.queues do
		-- What was under way is sent again.
		local after = self.down + self:takes()
		for _, waiting in queue do
			waiting.at = math.max(waiting.at, after)
		end
		self.last[way] = math.max(self.last[way], after)
	end
end

-- Everything that is there by now arrives.
function Line.step(self: any, way: Way, now: number)
	local breaks = self.breaks
	if breaks and now >= self.next then
		local long = breaks.from + (breaks.to - breaks.from) * self.random()
		self:cut(now, long)
		self.next = now + long + breaks.every * self.random()
	end
	local queue = self.queues[way]
	while queue[1] and queue[1].at <= now do
		(table.remove(queue, 1) :: Waiting).act()
	end
end

-- From now on it is a good one; what is under way still comes.
function Line.mend(self: any)
	self.breaks, self.next, self.lost = nil, math.huge, 0
end

return Line
