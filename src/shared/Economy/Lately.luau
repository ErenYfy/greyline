--!strict
-- What things sold for between players in the last days, so one knows what to
-- ask. A book for every shelf of the market, shared by all servers.
-- Kept as a share of what a thing costs new: a gun with a dear scope on it then
-- says as much as a bare one.

-- Of one day, in this order to stay small: which day, how many were sold, and
-- their middle, lowest and highest share.
export type Day = { number }
export type Book = { [string]: { Day } } -- by item id, the oldest day first

export type Seen = {
	count: number,
	mean: number,
	low: number,
	high: number,
	days: { number }, -- the middle of each day, the oldest first; 0 without a sale
}

local Lately = {}

Lately.DAYS = 14
local DAY = 86400
local MOST = 5 -- a present to a friend doesn't spoil it for all

local function round(share: number): number
	return math.floor(share * 1000 + 0.5) / 1000
end

local function tidy(days: { Day }, today: number)
	while days[1] and days[1][1] <= today - Lately.DAYS do
		table.remove(days, 1)
	end
end

function Lately.add(book: Book, id: string, share: number, now: number)
	local today = now // DAY
	for other, days in book do
		tidy(days, today)
		if #days == 0 then
			book[other] = nil
		end
	end
	share = round(math.clamp(share, 0.001, MOST))
	local days = book[id] or {}
	book[id] = days
	local last = days[#days]
	if last and last[1] >= today then -- also when another server's clock is ahead
		last[3] = round((last[3] * last[2] + share) / (last[2] + 1))
		last[2] += 1
		last[4], last[5] = math.min(last[4], share), math.max(last[5], share)
	else
		table.insert(days, { today, 1, share, share, share })
	end
end

-- nil when nobody bought one.
function Lately.seen(book: Book, id: string, now: number): Seen?
	local today = now // DAY
	local seen: Seen = { count = 0, mean = 0, low = math.huge, high = 0, days = table.create(Lately.DAYS, 0) }
	for _, day in book[id] or {} do
		local at = Lately.DAYS - math.max(0, today - day[1])
		if at >= 1 then
			seen.days[at] = day[3]
			seen.mean += day[3] * day[2]
			seen.count += day[2]
			seen.low, seen.high = math.min(seen.low, day[4]), math.max(seen.high, day[5])
		end
	end
	if seen.count == 0 then
		return nil
	end
	seen.mean /= seen.count
	return seen
end

return Lately
