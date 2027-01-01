--!strict
-- How enemies use a building: which corner to watch a door or a staircase from,
-- how to shoot out of a window without standing in it, and where in a house
-- someone who got away could be.
local Cover = require("./Cover")
local Places = require("./Places")
local Thoughts = require("./Thoughts")

type World = Thoughts.World
type Place = Places.Place
-- What it takes to know a room when it sees one.
export type Walls = {
	places: ((at: Vector3, reach: number) -> { Place })?,
	clear: (from: Vector3, to: Vector3) -> boolean,
}
export type Post = Thoughts.Post

local flat, about, between = Thoughts.flat, Thoughts.about, Thoughts.between

local Rooms = {}

local ROOF = Vector3.new(0, 16, 0)
local INSIDE = 30 -- studs to the nearest door or window of a room
local AROUND = 36 -- studs it looks for something to watch
local WINDOWS = 6 -- tried at most
local SILL = 2.6 -- studs back from the glass
local BESIDE = 1.7 -- studs from the edge of the window to the hiding place
local DARK = 5 -- studs back in the room, where nobody outside sees it well
local APART = 7 -- studs between two who hold the same room
local BACK = { 11, 8, 14, 6 }
local ASIDE = { 4, 7 }
local OTHER_FLOOR = 7
local OPEN = 10 -- studs that should be free in front of somebody on watch
local TRIES = 9
local EDGE = { 3, 6, 10, 15, 22 } -- studs beside someone hidden where they could show up
local STEPS = 4 -- points of a way that are looked at
local HIDING = 34 -- studs: how far someone gets while nobody looks

-- The side of a wall somebody is on, as the way from the wall to them.
local function toward(place: Place, from: Vector3): Vector3
	if place.kind == "stairs" or (from - place.at):Dot(place.out) >= 0 then
		return place.out
	end
	return -place.out
end

local function crowded(taken: { Vector3 }, at: Vector3, apart: number): boolean
	for _, other in taken do
		if flat(other, at) < apart and math.abs(other.Y - at.Y) < OTHER_FLOOR then
			return true
		end
	end
	return false
end

function Rooms.near(w: Walls, at: Vector3, reach: number): { Place }
	local places = w.places
	return if places then places(at, reach) else {}
end

function Rooms.inside(w: Walls, at: Vector3): boolean
	return #Rooms.near(w, at, INSIDE) > 0 and not w.clear(at + Cover.EYE, at + Cover.EYE + ROOF)
end

-- Cover at a window or a doorway: hidden beside it, one step from a clear shot.
-- `threat` is the eye it hides from.
function Rooms.window(
	w: World,
	from: Vector3,
	threat: Vector3,
	reach: number,
	taken: { Vector3 }
): Cover.Spot?
	local tried = 0
	for _, place in Rooms.near(w, from, reach) do
		if place.kind == "stairs" then
			continue
		end
		local n = toward(place, from)
		local across = (threat - place.at):Dot(n)
		-- They must be on the other side, and not in line with the wall.
		if across > -4 or math.abs((threat - place.at):Dot(place.side)) > -across * 2.5 then
			continue
		end
		tried += 1
		if tried > WINDOWS then
			return nil
		end
		local left = (threat - place.at):Dot(place.side) > 0
		for _, way in if left then { 1, -1 } else { -1, 1 } do
			local side = place.side * way
			local peek = w.ground(place.at + n * SILL + side * math.max(place.wide / 2 - 1.2, 0))
			local hide = w.ground(place.at + n * SILL + side * (place.wide / 2 + BESIDE))
			if
				peek
				and hide
				and not crowded(taken, hide, APART - 1)
				and w.clear(peek + Cover.EYE, threat)
				and not w.clear(threat, hide + Cover.EYE)
				and w.clear(hide + Cover.CHEST, peek + Cover.CHEST)
				-- In this room, not the one behind the next wall.
				and (flat(from, hide) < 8 or w.clear(from + Cover.EYE, hide + Cover.EYE))
			then
				return { position = hide, low = false, peek = peek }
			end
		end
	end
	return nil
end

-- What to aim at while someone is behind something: not the wall, but the edge
-- nearest to them, where they would come into view.
function Rooms.edge(w: World, from: Vector3, at: Vector3): Vector3
	local eye = from + Cover.EYE
	local chest = at + Cover.CHEST
	local line = (at - from) * Vector3.new(1, 0, 1)
	if line.Magnitude < 4 or w.clear(eye, chest) then
		return chest
	end
	local side = line.Unit:Cross(Vector3.yAxis)
	for _, aside in EDGE do
		for _, way in { side, -side } do
			if w.clear(eye, chest + way * aside) then
				return chest + way * aside
			end
		end
	end
	return chest
end

-- The way round to someone's side that shows least of itself to them: `goal` is
-- `wide` studs beside them. The places to go through, in order.
function Rooms.round(w: World, from: Vector3, at: Vector3, wide: number): { Vector3 }?
	local away = (from - at) * Vector3.new(1, 0, 1)
	away = if away.Magnitude > 1 then away.Unit else Vector3.xAxis
	local first = away:Cross(Vector3.yAxis) * (if w.random() < 0.5 then 1 else -1)
	local eye = at + Cover.EYE
	local best: { Vector3 }?, least = nil, math.huge
	for _, side in { first, -first } do
		local goal = w.ground(at + (side + away * 0.25).Unit * wide)
		if goal == nil then
			continue
		end
		local out = w.ground(from + side * wide)
		for _, way in if out then { { goal }, { out, goal } } else { { goal } } do
			local shown, before = 0, from
			for _, stop in way do
				for i = 1, STEPS do
					local on = before:Lerp(stop, i / STEPS) + Cover.CHEST
					shown += if w.clear(eye, on) then flat(before, stop) / STEPS else 0
				end
				before = stop
			end
			-- A longer way has to be worth it.
			shown += if #way > 1 then 8 else 0
			if shown < least then
				best, least = way, shown
			end
		end
	end
	return best
end

-- A corner that watches this door or staircase without standing in line with it.
function Rooms.corner(w: World, place: Place, from: Vector3, taken: { Vector3 }): Vector3?
	local n = toward(place, from)
	local mark = place.at + n * 0.8 + Cover.CHEST
	local first = if w.random() < 0.5 then 1 else -1
	for _, back in BACK do
		for _, aside in ASIDE do
			for _, way in { first, -first } do
				local try = place.at + n * back + place.side * way * (place.wide / 2 + aside)
				if crowded(taken, try, APART) or Cover.full(w, try) then
					continue
				end
				local at = w.ground(try)
				if at and w.clear(at + Cover.EYE, mark) then
					return at
				end
			end
		end
	end
	return nil
end

-- The way they would come: the door or staircase that is nearest to both. Nil
-- outside, and when nothing there leads to them.
function Rooms.entry(w: World, at: Vector3, threat: Vector3): Place?
	if not Rooms.inside(w, at) then
		return nil
	end
	local other = math.abs(threat.Y - at.Y) > OTHER_FLOOR
	local best: Place?, score = nil, math.huge
	for _, place in Rooms.near(w, at, AROUND) do
		if place.kind == "window" then
			continue
		end
		local way = flat(at, place.at) * 1.3 + flat(place.at, threat)
		-- Only stairs lead to another floor.
		way += if other and place.kind ~= "stairs" then 40 else 0
		way += if not other and place.kind == "stairs" then 40 else 0
		if way < score then
			best, score = place, way
		end
	end
	return best
end

-- Where to wait for somebody who is on the way: a corner, and what to aim at.
function Rooms.ambush(w: World, at: Vector3, threat: Vector3, taken: { Vector3 }): Post?
	local place = Rooms.entry(w, at, threat)
	local corner = place and Rooms.corner(w, place, at, taken)
	if place == nil or corner == nil then
		return nil
	end
	return { at = corner, look = place.at + Cover.CHEST, place = place, till = 0 }
end

-- A place to stand while nothing is going on. Everyone of a group watches
-- something else; outside they look away from each other.
function Rooms.post(w: World, from: Vector3, taken: { Post }): Post?
	local spots: { Vector3 }, watched: { [Place]: boolean } = {}, {}
	for _, post in taken do
		table.insert(spots, post.at)
		if post.place then
			watched[post.place] = true
		end
	end
	if Rooms.inside(w, from) then
		local places = Rooms.near(w, from, AROUND)
		for _ = 1, math.min(TRIES, #places) do
			-- The near ones more often.
			local place = places[1 + math.floor(w.random() ^ 1.6 * #places)]
			if watched[place] then
				continue
			end
			if place.kind == "window" then
				local n = toward(place, from)
				local at = w.ground(place.at + n * DARK)
				if
					at
					and not crowded(spots, at, APART)
					and not Cover.full(w, at)
					and w.clear(at + Cover.EYE, place.at + Cover.EYE)
				then
					return { at = at, look = place.at - n * 40 + Cover.CHEST, place = place, till = 0 }
				end
			else
				local at = Rooms.corner(w, place, from, spots)
				if at then
					return { at = at, look = place.at + Cover.CHEST, place = place, till = 0 }
				end
			end
		end
	end
	local last: Post?
	for _ = 1, TRIES do
		local angle = w.random() * 2 * math.pi
		local way = Vector3.new(math.cos(angle), 0, math.sin(angle))
		local at = from + way * between(w, 6, 15)
		if not crowded(spots, at, APART) and not Cover.full(w, at) then
			local spot = w.ground(at)
			if spot and w.clear(from + Cover.CHEST, spot + Cover.CHEST) then
				if w.clear(spot + Cover.EYE, spot + Cover.EYE + way * OPEN) then
					return { at = spot, look = spot + way * 40 + Cover.CHEST, place = nil, till = 0 }
				end
				-- A wall behind it: back to the wall, then.
				local back: Post = { at = spot, look = spot - way * 40 + Cover.CHEST, place = nil, till = 0 }
				last = back
			end
		end
	end
	return last
end

-- Where someone who was last seen `at` could be by now: there first, then the
-- way they ran, then whatever can't be seen from there, best of all behind the
-- next door. `taken` are the places friends are looking at already.
function Rooms.hiding(w: World, at: Vector3, running: Vector3, taken: { Vector3 }, count: number): { Vector3 }
	local list: { Vector3 } = {}
	local function add(place: Vector3?)
		if place and not crowded(list, place, APART) and not crowded(taken, place, 10) then
			table.insert(list, place)
		end
	end
	add(w.ground(at))
	local way = running * Vector3.new(1, 0, 1)
	local eye = at + Cover.EYE
	if way.Magnitude > 2 then
		way = way.Unit
		add(w.ground(at + way * 22) or w.ground(at + way * 11))
	end
	for _, place in Rooms.near(w, at, HIDING) do
		if #list >= count then
			break
		elseif place.kind == "window" then
			continue
		elseif place.kind == "stairs" then
			add(w.ground(place.at + place.out * 3))
			continue
		end
		local beyond = w.ground(place.at - toward(place, at) * 6)
		if beyond and not w.clear(eye, beyond + Cover.CHEST) then
			add(beyond)
		end
	end
	for i = 1, TRIES do
		if #list >= count then
			break
		end
		local place = w.ground(about(w, at + way * 8, 14 + 3 * i))
		if place and (i > TRIES - 3 or not w.clear(eye, place + Cover.CHEST)) then
			add(place)
		end
	end
	return list
end

return Rooms
