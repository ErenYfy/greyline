--!strict
-- Critically damped (or springier) motion that behaves the same at any frame
-- rate. Works on numbers and Vector3s.
local Spring = {}
Spring.__index = Spring

export type Spring<T> = {
	position: T,
	velocity: T,
	target: T,
	speed: number, -- how fast it settles, radians per second
	damping: number, -- 1 = no overshoot, lower = more bounce
	step: (self: Spring<T>, dt: number) -> T,
	push: (self: Spring<T>, velocity: T) -> (),
}

function Spring.new<T>(start: T, speed: number, damping: number): Spring<T>
	assert(damping > 0 and damping <= 1, "damping must be in (0, 1]")
	local value: any = start
	return setmetatable(
		{ position = value, velocity = value * 0, target = value, speed = speed, damping = damping },
		Spring
	) :: any
end

-- Exact solution of the damped oscillator, so a long frame can't blow it up.
function Spring.step(self: any, dt: number): any
	local w, z = self.speed, self.damping
	local offset = self.position - self.target
	local v = self.velocity
	local decay = math.exp(-z * w * dt)
	local newOffset, newVelocity
	if z >= 1 then
		local c = v + offset * w
		newOffset = (offset + c * dt) * decay
		newVelocity = (c - (offset + c * dt) * w) * decay
	else
		local wd = w * math.sqrt(1 - z * z)
		local s, c = math.sin(wd * dt), math.cos(wd * dt)
		local b = (v + offset * (z * w)) / wd
		newOffset = (offset * c + b * s) * decay
		newVelocity = (b * (wd * c) - offset * (wd * s)) * decay - newOffset * (z * w)
	end
	self.position = self.target + newOffset
	self.velocity = newVelocity
	return self.position
end

function Spring.push(self: any, velocity: any)
	self.velocity += velocity
end

return Spring
