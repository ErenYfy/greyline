--!strict
-- What an enemy does with itself while it waits somewhere: leans on a wall, talks
-- to a friend, looks over its gun. It only picks a place, a direction and a word;
-- the client shows the word (attribute `Idle`).
local Cover = require("./Cover")
local Thoughts = require("./Thoughts")

type World = Thoughts.World
type Body = Thoughts.Body
type Mind = Thoughts.Mind
type Pause = Thoughts.Pause

local flat, between = Thoughts.flat, Thoughts.between
local REACH = Thoughts.REACH

local Idle = {}

local WAYS = 8 -- directions it looks for a wall or a view
local WALL = 9 -- studs to a wall worth leaning on
local BACK = 1.6 -- studs from the wall to the middle of a body that leans on it
local ARM = 2.3 -- and of one that has a hand on it
local HANDS, FREE = 0.5, 12 -- how often it is that, and how far they want to see along the wall
local CHAT, FACING = 24, 5 -- studs to a friend worth walking over to, and between two who talk
local VIEW = { 90, 60, 35 }
local DAY: { [string]: boolean } = { road = true, gun = true } -- there is nothing to see at night
local NEXT_FROM, NEXT_TO = 5, 14 -- seconds between two of these

local function directions(w: World): { Vector3 }
	local list, first = {}, w.random()
	for i = 1, WAYS do
		local angle = (i / WAYS + first) * 2 * math.pi
		table.insert(list, Vector3.new(math.cos(angle), 0, math.sin(angle)))
	end
	return list
end

-- Back against the nearest wall, eyes on what is in front of it. Or beside it, one
-- hand on the wall, looking along it.
local function lean(w: World, b: Body): (Thoughts.Idle, Vector3?, Vector3?)
	local chest = b.position + Cover.CHEST
	for _, way in directions(w) do
		for distance = 2, WALL do
			-- Nothing lower than a head: a low box is nothing to lean on.
			if not w.clear(chest, chest + way * distance) then
				local high = b.position + Cover.EYE
				if w.clear(high, high + way * distance) then
					break
				end
				local along = way:Cross(Vector3.yAxis) -- the wall is on the left
				local wall = distance
				while wall > distance - 1 and not w.clear(chest, chest + way * (wall - 0.25)) do
					wall -= 0.25
				end
				local beside = w.random() < HANDS and w.ground(b.position + way * (wall - ARM))
				if beside and w.clear(beside + Cover.EYE, beside + Cover.EYE + along * FREE) then
					return "wall", beside, beside + along * 20 + REACH * 3
				end
				local at = w.ground(b.position + way * (distance - BACK))
				if at then
					return "lean", at, at - way * 20 + REACH * 3
				end
				break
			end
		end
	end
	return "lean", nil, nil
end

-- The way one sees furthest.
local function road(w: World, b: Body): Vector3?
	local eye = b.position + Cover.EYE
	for _, far in VIEW do
		for _, way in directions(w) do
			if w.clear(eye, eye + way * far) then
				return eye + way * far
			end
		end
	end
	return nil
end

-- A friend who has nothing to do either. Both turn to each other.
local function talk(m: Mind, w: World, b: Body, till: number): Pause?
	for _, member in m.squad.members do
		local other = member.mind :: Mind
		local distance = flat(member.position, b.position)
		if other == m or distance > CHAT or other.pause or w.now - other.idleAt > 1 then
			continue
		end
		local eye, his = b.position + Cover.EYE, member.position + Cover.EYE
		if not w.clear(eye, his) then
			continue
		end
		local way = if distance > 1 then (b.position - member.position).Unit else Vector3.xAxis
		local at = if distance > FACING then w.ground(member.position + way * FACING) else b.position
		if at then
			other.pause = { what = "talk", at = member.position, look = at + Cover.EYE, till = till }
			return { what = "talk", at = at, look = his, till = till }
		end
	end
	return nil
end

local function pick(m: Mind, w: World): Thoughts.Idle
	local total, words = 0, {}
	for word, weight in m.character.idles do
		if not (w.dark and DAY[word]) then
			total += weight
			table.insert(words, word)
		end
	end
	table.sort(words) -- a table without order would make every test another one
	local roll = w.random() * total
	for _, word in words do
		roll -= m.character.idles[word]
		if roll <= 0 then
			return word :: Thoughts.Idle
		end
	end
	return "look"
end

local function start(m: Mind, w: World, b: Body): Pause?
	local what, till = pick(m, w), w.now + between(w, 5, 14)
	local ahead = b.position + b.look * 12 + REACH * 3
	if what == "talk" then
		return talk(m, w, b, till)
	elseif what == "lean" then
		local how, at, look = lean(w, b)
		return if at and look then { what = how, at = at, look = look, till = till } else nil
	elseif what == "road" then
		local far = road(w, b)
		return if far then { what = what, at = b.position, look = far, till = till } else nil
	elseif what == "gun" then
		if not b.armed then
			return nil
		end
		ahead = b.position + b.look * 4 + REACH
	end
	return { what = what, at = b.position, look = ahead, till = till }
end

-- What it does right now, or nil to just stand and look round. Only call it for
-- someone who has nowhere to be.
function Idle.step(m: Mind, w: World, b: Body): Pause?
	local pause = m.pause
	if w.now - m.idleAt > 2 then
		m.nextPause = w.now + between(w, NEXT_FROM, NEXT_TO) * 0.5 -- has a look round first
		pause = nil -- has been somewhere else since: that wall is behind them
	end
	m.idleAt = w.now
	if pause and w.now >= pause.till then
		pause = nil
	elseif pause == nil and w.now >= m.nextPause then
		pause = start(m, w, b)
		m.nextPause = (if pause then pause.till else w.now) + between(w, NEXT_FROM, NEXT_TO)
	end
	m.pause = pause
	return pause
end

return Idle
