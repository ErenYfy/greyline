--!strict
-- Each tree owns its running state. The caller supplies the blackboard and elapsed time.

export type Status = "success" | "failure" | "running"
export type Node<B> = {
	tick: (self: Node<B>, bb: B, dt: number) -> Status,
	reset: (self: Node<B>) -> (),
}

local BT = {}

-- Decimal ticks can accumulate just above or below the duration by roundoff.
local TIME_TOLERANCE = 1e-12

function BT.action<B>(fn: (bb: B, dt: number) -> Status, onReset: (() -> ())?): Node<B>
	return {
		tick = function(_self: Node<B>, bb: B, dt: number): Status
			return fn(bb, dt)
		end,
		reset = function(_self: Node<B>)
			if onReset then
				onReset()
			end
		end,
	}
end

function BT.condition<B>(fn: (bb: B) -> boolean): Node<B>
	return BT.action(function(bb: B, _dt: number): Status
		return if fn(bb) then "success" else "failure"
	end)
end

-- Sequences advance on success and selectors advance on failure.
local function composite<B>(children: { Node<B> }, advanceOn: "success" | "failure", reactive: boolean): Node<B>
	local running: number? = nil

	local function reset()
		running = nil
		for _, child in children do
			child:reset()
		end
	end

	return BT.action(function(bb: B, dt: number): Status
		local previous = running
		local first = if reactive then 1 else previous or 1
		running = nil
		for i = first, #children do
			local status: Status = children[i]:tick(bb, dt)
			if status == advanceOn then
				continue
			end
			if previous and i < previous then
				children[previous]:reset()
			end
			if status == "running" then
				running = i
			elseif status == "failure" then
				reset()
			end
			return status
		end
		return advanceOn
	end, reset)
end

function BT.sequence<B>(children: { Node<B> }): Node<B>
	return composite(children, "success", false)
end

function BT.selector<B>(children: { Node<B> }): Node<B>
	return composite(children, "failure", false)
end

function BT.reactiveSelector<B>(children: { Node<B> }): Node<B>
	return composite(children, "failure", true)
end

function BT.inverter<B>(child: Node<B>): Node<B>
	return BT.action(function(bb: B, dt: number): Status
		local status: Status = child:tick(bb, dt)
		if status == "running" then
			return status
		end
		return if status == "success" then "failure" else "success"
	end, function()
		child:reset()
	end)
end

function BT.succeeder<B>(child: Node<B>): Node<B>
	return BT.action(function(bb: B, dt: number): Status
		return if child:tick(bb, dt) == "running" then "running" else "success"
	end, function()
		child:reset()
	end)
end

function BT.cooldown<B>(seconds: number, child: Node<B>): Node<B>
	local remaining = 0
	return BT.action(function(bb: B, dt: number): Status
		if remaining > 0 then
			remaining -= dt
			if remaining > seconds * TIME_TOLERANCE then
				return "failure"
			end
			remaining = 0
		end
		local status: Status = child:tick(bb, dt)
		if status == "success" then
			remaining = seconds
		end
		return status
	end, function()
		remaining = 0
		child:reset()
	end)
end

function BT.timeout<B>(seconds: number, child: Node<B>): Node<B>
	local elapsed = 0
	local function reset()
		elapsed = 0
		child:reset()
	end

	return BT.action(function(bb: B, dt: number): Status
		local status: Status = child:tick(bb, dt)
		if status ~= "running" then
			elapsed = 0
			return status
		end
		elapsed += dt
		if elapsed > seconds + seconds * TIME_TOLERANCE then
			reset()
			return "failure"
		end
		return "running"
	end, reset)
end

function BT.repeatUntilFail<B>(child: Node<B>): Node<B>
	-- Yield between repetitions even if the child completes immediately.
	return BT.action(function(bb: B, dt: number): Status
		local status: Status = child:tick(bb, dt)
		if status == "failure" then
			return "success"
		elseif status == "success" then
			child:reset()
		end
		return "running"
	end, function()
		child:reset()
	end)
end

return table.freeze(BT)
