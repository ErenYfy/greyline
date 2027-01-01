--!strict
-- Keeps them from standing inside each other, also when two groups meet in one
-- small room: nobody picks a place that somebody has or is on the way to, a room
-- takes two, and whoever still ends up at somebody's shoulder steps away.
local Cover = require("./Cover")
local Memory = require("./Memory")
local Tells = require("./Tells")
local Thoughts = require("./Thoughts")

type World = Thoughts.World
type Body = Thoughts.Body
type Order = Thoughts.Order
type Mind = Thoughts.Mind

local Apart = {}

Apart.TOUCH = 3.4 -- standing closer than this looks like one body
local CLOSE = 2.2 -- and this while nothing is wrong
local SETTLED = 2 -- studs to where somebody is going: as good as there
local SHORT = 7 -- studs before a taken place where it stops
local TRIES = 8
local STEPS = { 5, 7.5 } -- studs to step away
local GOES, AGAIN = 3, 1.5 -- seconds it may take, and until it looks for room again
local LOOKS = 10
local FLOOR = 4 -- studs up or down is another floor

-- What keeps them together on purpose, or must not be held up.
local LETS: { [string]: boolean } = {
	blind = true,
	charge = true,
	creep = true,
	dodge = true,
	flee = true,
	lamp = true,
	loot = true,
	rise = true,
	screen = true,
	shield = true,
	startled = true,
	strike = true,
	walk = true,
	["yield"] = true,
}

local flat = Thoughts.flat

local function still(other: Cover.Other): boolean
	return other.goal == nil or flat(other.goal, other.at) < SETTLED
end

-- Somebody who stands within `near` studs of this place.
local function standing(w: World, at: Vector3, near: number): Cover.Other?
	for _, other in (w.others :: any)(at, near + FLOOR) do
		if still(other) and math.abs(other.at.Y - at.Y) < FLOOR and flat(other.at, at) < near then
			return other
		end
	end
	return nil
end

-- Somebody is there or comes there.
local function meant(w: World, at: Vector3): boolean
	for _, other in (w.others :: any)(at, LOOKS) do
		local place = other.goal or other.at
		if math.abs(place.Y - at.Y) < FLOOR and flat(place, at) < Cover.APART then
			return true
		end
	end
	return false
end

-- Room to step to, out of sight of whoever they fight if it is hidden now.
local function room(m: Mind, w: World, b: Body, from: Vector3): Vector3?
	local worst = Memory.worst(m.memory, b.position)
	local threat = if worst then worst.position + Cover.EYE else nil
	local hidden = threat ~= nil and not w.clear(threat, b.position + Cover.LOW)
	local away = (b.position - from) * Vector3.new(1, 0, 1)
	local start = if away.Magnitude > 0.1 then math.atan2(away.Z, away.X) else w.random() * 2 * math.pi
	for _, far in STEPS do
		for i = 0, TRIES - 1 do
			-- Straight away first, then ever further round to both sides.
			local turn = math.ceil(i / 2) * (if i % 2 == 0 then 1 else -1) * 2 * math.pi / TRIES
			local angle = start + turn
			local try = b.position + Vector3.new(math.cos(angle), 0, math.sin(angle)) * far
			local at = w.ground(try)
			if
				at
				and not Thoughts.leashed(m, at)
				and w.clear(b.position + Cover.CHEST, at + Cover.CHEST)
				and not meant(w, at)
				and not (hidden and w.clear(threat :: Vector3, at + Cover.LOW))
			then
				return at
			end
		end
	end
	return nil
end

-- Changes what it is about to do where that ends inside somebody.
function Apart.step(m: Mind, w: World, b: Body, order: Order)
	m.blocked = false
	if w.others == nil or LETS[order.state] or order.idle or order.opens or order.strikes then
		m.aside = nil
		return
	end
	-- At a fire or a rail they stand together, with room made for each of them.
	local calm = Tells.QUIET[order.state]
	local touch = if calm then CLOSE else Apart.TOUCH
	local goal = order.move
	if goal then
		m.aside = nil
		local far = flat(goal, b.position)
		if
			far < SHORT
			and far > 0.5
			and (standing(w, goal, touch) or (not calm and Cover.full(w, goal, true)))
		then
			-- Taken: this is as far as it goes. It takes the way as shut (Body.stuck).
			m.blocked = true
			order.move = nil
		end
		return
	end
	local aside = m.aside
	if aside == nil then
		if w.now < m.nextAside then
			return
		end
		local other = standing(w, b.position, touch)
		if other == nil then
			return
		end
		m.nextAside = w.now + AGAIN
		local at = room(m, w, b, other.at)
		if at == nil then
			return
		end
		aside = { at = at, till = w.now + GOES }
		m.aside = aside
	end
	local way = aside :: { at: Vector3, till: number }
	if w.now >= way.till or (b.stuck and w.now > way.till - GOES + 0.5) or flat(way.at, b.position) < 1.5 then
		m.aside, m.nextAside = nil, w.now + AGAIN
		return
	end
	order.move, order.pace = way.at, if m.fight then "jog" else "walk"
end

return Apart
