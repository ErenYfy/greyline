--!strict
-- Token-bucket rate limiter keyed by player (or any key).
-- Every remote handled by the server goes through one of these so a client
-- cannot flood requests. Pure module; the clock is injectable for tests.

export type RateLimiter = {
	check: (self: RateLimiter, key: any) -> boolean,
	forget: (self: RateLimiter, key: any) -> (),
}

type Bucket = { tokens: number, last: number }

local RateLimiter = {}

-- `ratePerSecond` tokens are refilled per second up to `burst`.
function RateLimiter.new(ratePerSecond: number, burst: number, clock: (() -> number)?): RateLimiter
	assert(ratePerSecond > 0 and burst >= 1, "invalid rate limiter settings")
	local now = clock or os.clock
	local buckets: { [any]: Bucket } = {}

	local limiter = {}

	function limiter.check(_self: RateLimiter, key: any): boolean
		local t = now()
		local bucket = buckets[key]
		if bucket == nil then
			bucket = { tokens = burst, last = t }
			buckets[key] = bucket
		end
		bucket.tokens = math.min(burst, bucket.tokens + (t - bucket.last) * ratePerSecond)
		bucket.last = t
		if bucket.tokens >= 1 then
			bucket.tokens -= 1
			return true
		end
		return false
	end

	function limiter.forget(_self: RateLimiter, key: any)
		buckets[key] = nil
	end

	return (limiter :: any) :: RateLimiter
end

return table.freeze(RateLimiter)
