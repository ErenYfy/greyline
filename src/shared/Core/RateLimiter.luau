--!strict
-- Token bucket: `burst` calls at once, refilled at `perSecond`.
local RateLimiter = {}
RateLimiter.__index = RateLimiter

export type RateLimiter = {
	allow: (self: RateLimiter, key: any, now: number) -> boolean,
	forget: (self: RateLimiter, key: any) -> (),
}

function RateLimiter.new(perSecond: number, burst: number): RateLimiter
	return setmetatable({ perSecond = perSecond, burst = burst, buckets = {} }, RateLimiter) :: any
end

function RateLimiter.allow(self: any, key: any, now: number): boolean
	local bucket = self.buckets[key]
	if bucket == nil then
		bucket = { tokens = self.burst, at = now }
		self.buckets[key] = bucket
	end
	bucket.tokens = math.min(self.burst, bucket.tokens + math.max(0, now - bucket.at) * self.perSecond)
	bucket.at = now
	if bucket.tokens < 1 then
		return false
	end
	bucket.tokens -= 1
	return true
end

function RateLimiter.forget(self: any, key: any)
	self.buckets[key] = nil
end

return RateLimiter
