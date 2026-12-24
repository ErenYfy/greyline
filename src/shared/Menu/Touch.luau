--!strict
-- What a finger on a menu means. A short touch is a tap, a finger that stays
-- picks something up, and one that moves at once swipes the page. A second
-- finger turns what the first one holds.
local Touch = {}

Touch.HOLD = 0.28 -- seconds until a finger that stays picks up
Touch.SLOP = 12 -- pixels it may move by then

export type Finger = {
	id: any,
	x: number,
	y: number,
	startX: number,
	startY: number,
	since: number,
	doing: "waiting" | "holding" | "swiping",
}

export type Event = {
	kind: "tap" | "hold" | "drop" | "swipe" | "turn",
	dx: number, -- swipe: how far since the last one
	dy: number,
}

local function event(kind: any, dx: number?, dy: number?): Event
	return { kind = kind, dx = dx or 0, dy = dy or 0 }
end

function Touch.down(finger: Finger?, id: any, x: number, y: number, now: number): (Finger, Event?)
	if finger then
		return finger, if finger.doing == "holding" then event("turn") else nil
	end
	return { id = id, x = x, y = y, startX = x, startY = y, since = now, doing = "waiting" }, nil
end

function Touch.move(finger: Finger, id: any, x: number, y: number): Event?
	if finger.id ~= id then
		return nil
	end
	local dx, dy = x - finger.x, y - finger.y
	if finger.doing == "waiting" then
		if math.abs(x - finger.startX) + math.abs(y - finger.startY) <= Touch.SLOP then
			return nil -- the finger stays where it came down, for a steady tap
		end
		finger.doing = "swiping"
	end
	finger.x, finger.y = x, y
	return if finger.doing == "swiping" then event("swipe", dx, dy) else nil
end

-- Call every frame.
function Touch.step(finger: Finger, now: number): Event?
	if finger.doing == "waiting" and now - finger.since >= Touch.HOLD then
		finger.doing = "holding"
		return event("hold")
	end
	return nil
end

-- Returns the finger while another one was lifted.
function Touch.up(finger: Finger, id: any): (Finger?, Event?)
	if finger.id ~= id then
		return finger, nil
	elseif finger.doing == "waiting" then
		return nil, event("tap")
	end
	return nil, if finger.doing == "holding" then event("drop") else nil
end

return Touch
