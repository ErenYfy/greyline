--!strict
-- What an enemy does while it isn't fighting (yet): looks for someone it lost,
-- goes to see what made that noise, walks about, stands somewhere.
local Cover = require("./Cover")
local Idle = require("./Idle")
local Memory = require("./Memory")
local Natures = require("./Natures")
local Outings = require("./Outings")
local Rollcall = require("./Rollcall")
local Rooms = require("./Rooms")
local Squad = require("./Squad")
local Sweep = require("./Sweep")
local Thoughts = require("./Thoughts")

type World = Thoughts.World
type Body = Thoughts.Body
type Order = Thoughts.Order
type Mind = Thoughts.Mind
type Search = Thoughts.Search

local flat, plain, about, between, leashed =
	Thoughts.flat, Thoughts.plain, Thoughts.about, Thoughts.between, Thoughts.leashed
local REACH, ARRIVE, HURT = Thoughts.REACH, Thoughts.ARRIVE, Thoughts.HURT

local Quiet = {}

local LISTEN = 45 -- seconds before it waits for a noise again
local STALK = 26 -- studs to a hiding place at which it slows down
local BEHIND = 6 -- studs behind a friend who searches
local KEEPS = 8 -- studs that place may be off before they look for a new one
local FURTHER = 26 -- studs the second round is further out
local HURRY = 45 -- studs from which on it doesn't look into every corner on the way at night
local INDOORS = 45 -- studs those who hold a building go for something in it
local AHEAD, SAME = 9, 4 -- studs a walking friend's goal lies ahead of their place, and is as good as reached
local ELSEWHERE = 12 -- studs it may be off before they go for another one half way
local KERB = 1.5 -- studs up or down that are still the same floor
local AHEAD_BY = 5 -- studs ahead of their place they stop, and behind it they walk on
local WAITS = 18 -- studs from their place at which they go there even if that is back
local TRIES = 4
local DETOUR = 60 -- studs more
local STOREY = 3 -- a stud up or down is as far as this many along the floor
local OPEN, LOOKS = 10, 5 -- studs that should be free where they look, and how often they try
local BACK, LEAVES = 2, 22 -- times as far is a place behind them, and studs from their leader at which they give theirs up
local HERE, NEAR, APART = 12, 18, 5 -- studs of a way that staying is worth, as long as it's this near to their leader and far from the others
local PASSES, GONE = 4, 32 -- studs they are nearer to where the leader goes, and how far that one may get meanwhile
local HOMESICK = 90 -- studs from home at which it goes back after a search

-- Where to point the gun while someone or something is behind a corner. Asks the
-- map only when it or they have moved.
function Quiet.aim(m: Mind, w: World, b: Body, of: Vector3): Vector3
	local aim = m.aim
	if aim == nil or flat(aim.of, of) > 2 or flat(aim.from, b.position) > 2 then
		aim = { of = of, from = b.position, at = Rooms.edge(w, b.position, of) }
		m.aim = aim
	end
	return (aim :: Thoughts.Aim).at
end

-- `running` is how they moved, nil for a mere noise: that is worth one look round.
function Quiet.startSearch(m: Mind, w: World, around: Vector3, running: Vector3?)
	local places: { Vector3 } = {}
	local way, taken = running or Vector3.zero, Squad.searched(m.squad, m)
	-- Two go together. The third looks elsewhere.
	local with = if m.kind.nature ~= "post" then Squad.partner(m.squad, m, around) else nil
	if with == nil and m.kind.nature ~= "post" then
		for _, place in Rooms.hiding(w, around, way, taken, m.character.looks) do
			if not leashed(m, place) then
				table.insert(places, place)
			end
		end
	end
	m.search = {
		around = around,
		places = places,
		waitTill = w.now + 1.5,
		turn = w.random() * 6,
		running = way,
		seen = {},
		round = if running then 0 else m.character.rounds,
		with = with,
	}
	m.wary = w.now + 60
end

-- Some way to look that isn't a wall right in front of their nose, if there is one.
local function open(w: World, from: Vector3, tries: number): Vector3
	local way = Vector3.zero
	for _ = 1, tries do
		local angle = w.random() * 2 * math.pi
		way = Vector3.new(math.cos(angle), 0, math.sin(angle))
		if w.clear(from + Cover.EYE, from + Cover.EYE + way * OPEN) then
			break
		end
	end
	return way * 30
end

local function lookAround(m: Mind, w: World, b: Body, order: Order)
	if m.glance == nil or w.now >= m.glanceTill then
		m.glance = open(w, b.position, LOOKS)
		m.glanceTill = w.now + between(w, 1, 2.8)
	end
	order.look = b.position + REACH * 3 + (m.glance :: Vector3)
end

-- Turns gun and light from one doorway or corner to the next.
local function sweep(w: World, b: Body, search: Search, order: Order, toward: Vector3?)
	local now = Sweep.step(search.sweep, w, b.position, b.look, toward)
	search.sweep = now
	order.look, order.sweep = now.at, true
end

-- Next to the friend who searches, looking where that one doesn't.
local function guarding(m: Mind, w: World, b: Body, search: Search, friend: Mind): Order?
	local at, theirs = Squad.where(m.squad, friend), friend.search
	if at == nil or theirs == nil or theirs.with ~= nil then
		return nil
	end
	local order = plain("search")
	order.reload = b.rounds < b.magSize * 0.5 and b.spares
	local place = theirs.places[1] or theirs.around
	local way = (at - place) * Vector3.new(1, 0, 1)
	way = if way.Magnitude > 1 then way.Unit else Vector3.xAxis
	local side = way:Cross(Vector3.yAxis)
	-- Not along with every step of theirs, or it's stop and go all the time.
	local spot = search.stand
	if spot == nil or flat(spot, at + way * BEHIND) > KEEPS then
		spot = w.ground(at + way * BEHIND + side * 3) or w.ground(at + way * BEHIND)
		search.stand = spot
	end
	if spot and flat(spot, b.position) > 3 and not b.stuck then
		order.move = spot
		order.pace = if flat(spot, b.position) > 14 then "jog" else "walk"
	end
	if order.move == nil or flat(b.position, at) < BEHIND * 2 then
		if w.now >= m.glanceTill or m.glance == nil then
			-- Behind them and to the sides, and now and then the same way.
			m.glance = (way + side * between(w, -1.5, 1.5)) * 30
			m.glanceTill = w.now + between(w, 1.2, 3)
		end
		order.look = b.position + REACH * 3 + (m.glance :: Vector3)
	end
	search.waitTill = w.now
	return order
end

-- From one place to the next one near it, not to and fro.
local function nearestFirst(places: { Vector3 }, from: Vector3)
	local best, away = 1, math.huge
	for i, place in places do
		local far = flat(place, from) + math.abs(place.Y - from.Y) * STOREY
		if far < away then
			best, away = i, far
		end
	end
	if best > 1 then
		table.insert(places, 1, table.remove(places, best) :: Vector3)
	end
end

-- Been everywhere. The patient ones start again, further out.
local function over(m: Mind, w: World, search: Search)
	if search.with == nil and search.round < m.character.rounds then
		local on = search.running * Vector3.new(1, 0, 1)
		local further = search.around
			+ (if on.Magnitude > 2 then on.Unit else about(w, Vector3.zero, 1)) * FURTHER
		local taken = Squad.searched(m.squad, m)
		table.move(search.seen, 1, #search.seen, #taken + 1, taken)
		local around = w.ground(further) or search.around
		search.round += 1
		search.places = {}
		for _, place in Rooms.hiding(w, around, search.running, taken, m.character.looks - 1) do
			if not leashed(m, place) then
				table.insert(search.places, place)
			end
		end
		if #search.places > 0 then
			return
		end
	end
	m.search = nil
	m.wary = w.now + 90 -- they were here, and may come back
	if flat(m.home, search.around) > HOMESICK and not leashed(m, m.home) then
		m.patrolTo = m.home
	end
end

function Quiet.searching(m: Mind, w: World, b: Body, search: Search): Order
	if search.with then
		local order = guarding(m, w, b, search, search.with :: Mind)
		if order then
			return order
		end
		search.with = nil
	end
	local order = plain("search")
	order.reload = b.rounds < b.magSize * 0.9 and b.spares and not Squad.loading(m.squad, m)
	local place = search.places[1]
	if w.now < search.waitTill or place == nil then
		if place == nil and w.now >= search.waitTill then
			over(m, w, search)
		end
		sweep(w, b, search, order, nil)
		return order
	end
	local distance = flat(b.position, place)
	if distance <= ARRIVE or b.stuck then
		table.insert(search.seen, table.remove(search.places, 1) :: Vector3)
		nearestFirst(search.places, b.position)
		search.waitTill = w.now + between(w, 1.5, 3.5)
		return order
	end
	order.move, order.pace = place, "jog"
	local toward = (place - b.position) * Vector3.new(1, 0, 1)
	-- On the stairs or round a house the way leads off from there first.
	local facing = Squad.facing(m.squad, m) or toward
	local round = facing:Dot(toward) < 0
	if m.character.stalks and distance < STALK and not round then
		-- Step by step, gun on the corner they would come out from.
		order.pace, order.look = "walk", Quiet.aim(m, w, b, place)
	elseif (w.dark or round) and distance < HURRY then
		-- Nobody runs into the dark. The light goes left and right of the way.
		order.pace = "walk"
		sweep(w, b, search, order, if round then facing else toward)
	end
	return order
end

function Quiet.checking(m: Mind, w: World, b: Body, lead: Memory.Lead): Order
	local order = plain("check")
	-- Everyone from another side, or they'd all end up in one spot.
	local goal = w.ground(lead.position + m.lane) or w.ground(lead.position) or lead.position
	local distance = flat(b.position, goal)
	if distance <= 8 or b.stuck or leashed(m, lead.position) then
		m.memory.lead = nil
		if not leashed(m, lead.position) then
			Quiet.startSearch(m, w, lead.position, nil)
		end
		order.look = lead.position + REACH
		return order
	end
	lead.at = math.max(lead.at, w.now - 15) -- on its way: don't let it go stale
	if w.now - m.hurtAt > HURT and lead.weight < 0.25 and distance < 60 then
		-- A faint noise nearby: stop and listen a moment, then have a look.
		if m.restTill < lead.at then
			m.restTill = lead.at + 1.6
		end
		if w.now < m.restTill then
			order.look = lead.position + REACH
			return order
		end
	end
	-- Inside, some let them come: they watch the way in for a while.
	local post = m.post
	if post == nil and w.now - m.listened > LISTEN then
		m.listened = w.now
		if w.random() > m.kind.bold and distance > 14 then
			post = Rooms.ambush(w, b.position, lead.position, Squad.taken(m.squad, m))
			if post then
				post.till = w.now + between(w, 7, 15)
			end
			m.post = post
		end
	end
	if post and w.now < post.till and not b.stuck then
		order.state, order.look = "listen", post.look
		if flat(b.position, post.at) > 2 then
			order.move, order.pace = post.at, "jog"
		else
			order.crouch = true
		end
		return order
	end
	m.post = nil
	order.move = goal
	order.pace = if distance > 90 then "jog" else "walk"
	return order
end

-- Kills time where it stands, if it feels like it. True when it does.
local function idles(m: Mind, w: World, b: Body, order: Order): boolean
	local pause = Idle.step(m, w, b)
	if pause == nil then
		return false
	end
	if flat(pause.at, b.position) > (if pause.what == "wall" then 0.7 else 1.5) and not b.stuck then
		order.move = pause.at
	else
		order.idle, order.look = pause.what, pause.look
		order.crouch = pause.what == "crouch"
	end
	return true
end

-- Watches their own side of the way while they walk. At night the light goes from
-- there to the way ahead and back.
local function strolls(m: Mind, w: World, b: Body, order: Order, way: Vector3, side: number)
	if way.Magnitude < 0.1 then
		return
	end
	local out = way.Unit:Cross(Vector3.yAxis) * side
	local swing = math.sin(w.now * (if w.dark then 0.7 else 0.42) + m.home.X + Squad.index(m.squad, m) * 2.3)
	-- By day mostly ahead, with a look over there now and then.
	local much = if w.dark then 0.25 + 0.45 * swing else math.max(0, swing - 0.35) * 1.1
	order.look = b.position + Cover.EYE + (way.Unit + out * much) * 40
end

-- Their place beside the way the leader took, or on it where a wall is in between.
-- Where the leader has `walked` already there is always room, on narrow stairs too.
local function room(w: World, place: Vector3, on: Vector3, walked: boolean): Vector3?
	local beside = w.ground(place)
	local fits = beside
		and math.abs(beside.Y - on.Y) < KERB
		and w.clear(on + Cover.CHEST, place + Cover.CHEST)
	return if fits then beside else w.ground(on) or (if walked then on else nil)
end

-- Whoever leads sets off and comes their way: they let them pass, then go along.
local function passes(m: Mind, b: Body, leader: Mind, at: Vector3): boolean
	local to, place = leader.patrolTo, m.beside
	if to == nil or flat(at, b.position) > GONE then
		return false
	end
	local ahead = flat(at, to) - flat(b.position, to)
	if m.lets then
		return ahead > 0
	end
	-- Or they are going along already, and that one has turned round.
	return ahead > PASSES and (place == nil or flat(place, to) > flat(b.position, to))
end

-- Walks beside whoever leads, as long as that one walks.
local function along(
	m: Mind,
	w: World,
	b: Body,
	leader: Mind,
	place: Vector3,
	facing: Vector3,
	order: Order
): boolean
	if leader.patrolTo == nil or b.stuck then
		m.beside = nil
		return false
	end
	local behind = Squad.behind(m.squad, m)
	if behind < (if m.beside then -AHEAD_BY else AHEAD_BY) then
		m.beside = nil
		return false -- too far ahead: waits for them
	end
	local goal, on = Squad.place(m.squad, m, AHEAD)
	local old = m.beside
	if goal and (old == nil or flat(old, goal) > ELSEWHERE or flat(old, b.position) < SAME) then
		old = room(w, goal, on, false) or Squad.walked(m.squad, m, AHEAD)
		m.beside = old
	end
	if old == nil then
		return false
	end
	m.post = nil -- on the way: where they stood before is behind them
	order.state, order.move = "follow", old
	order.pace = if behind > 14 then "jog" else "walk"
	if order.pace == "walk" then
		local side = facing:Cross(Vector3.yAxis):Dot(b.position - (Squad.where(m.squad, leader) or place))
		strolls(m, w, b, order, facing, if side >= 0 then 1 else -1)
	end
	return true
end

-- Of a few places round `around` the one that is least of a way for them, and
-- rather one ahead than back where they just came from.
local function handy(m: Mind, w: World, b: Body, around: Vector3): Rooms.Post?
	local facing = Squad.facing(m.squad, m)
	local best: Rooms.Post?, least = nil, math.huge
	local taken = Squad.posts(m.squad, m)
	if flat(b.position, around) < NEAR and w.clear(around + Cover.CHEST, b.position + Cover.CHEST) then
		local alone = flat(b.position, around) > APART
		for _, post in taken do
			alone = alone and flat(post.at, b.position) > APART
		end
		if alone then
			-- Right where they are is good enough, if it's any way to somewhere better.
			local look = b.position + open(w, b.position, LOOKS) + Cover.CHEST
			local here: Rooms.Post = { at = b.position, look = look, till = 0 }
			best, least = here, HERE
		end
	end
	for _ = 1, TRIES do
		local post = Rooms.post(w, around, taken)
		if post == nil then
			break
		end
		local way = (post.at - b.position) * Vector3.new(1, 0, 1)
		local far = way.Magnitude + math.abs(post.at.Y - b.position.Y) * STOREY
		far *= if facing and facing:Dot(way) < 0 then BACK else 1
		-- Behind a wall: it may be a long way round.
		far += if w.clear(around + Cover.CHEST, post.at + Cover.CHEST) then 0 else DETOUR
		if far < least then
			best, least = post, far
		end
	end
	return best
end

-- Stands somewhere sensible while nothing is going on, and looks round now and
-- then. `near` keeps them in the same room. Nil when there is nowhere to stand.
local function standing(m: Mind, w: World, b: Body, around: Vector3, near: boolean): Order?
	local post = m.post
	if post == nil or w.now >= post.till or (b.stuck and flat(b.position, post.at) > 2) then
		post = if near then handy(m, w, b, around) else Rooms.post(w, around, Squad.posts(m.squad, m))
		m.post = post
		if post == nil then
			return nil
		end
		post.till = w.now + between(w, 25, 60)
		m.glance = nil
	end
	assert(post, "nowhere to stand")
	local order = plain("post")
	if m.pause and idles(m, w, b, order) then
		return order
	end
	if flat(b.position, post.at) > 2 then
		order.move = post.at
		return order
	end
	if idles(m, w, b, order) then
		return order
	end
	if w.now >= m.glanceTill or m.glance == nil then
		local at = if w.random() < 0.3 then about(w, post.look, 30) else post.look
		m.glance = at - b.position - REACH * 3
		m.glanceTill = w.now + between(w, 2, 6)
	end
	order.look = b.position + REACH * 3 + (m.glance :: Vector3)
	return order
end

local function calm(m: Mind, w: World, b: Body): Order
	local order = plain("patrol")
	order.reload = b.rounds < b.magSize * 0.9 and b.spares
	order.heal = b.heals > 0 and (b.bleeding or b.health < 0.6)
	if order.heal or b.healing then
		order.crouch = true
		return order
	end
	local own = Natures.calm(m, w, b)
	if own then
		if own.move == nil and own.look == nil then
			lookAround(m, w, b, own)
		end
		return own
	end
	local outing = Outings.step(m, w, b)
	if outing then
		return outing
	end
	local rolls = Rollcall.step(m, w, b)
	if rolls then
		if rolls.move == nil and rolls.look == nil then
			lookAround(m, w, b, rolls)
		end
		return rolls
	end
	local leader = Squad.leader(m.squad)
	if m.squad.holds then
		if leader == m and Outings.start(m, w, b, INDOORS) then
			return Outings.step(m, w, b) or order
		end
		local order = standing(m, w, b, m.home, false)
		if order then
			return order
		end
	end
	if leader ~= m and leader ~= nil and m.kind.ward and leader.kind.id == m.kind.ward then
		-- Guards don't spread out: wherever he is, they are round him.
		local place = Squad.round(m.squad, m)
		local spot = if place then w.ground(place) else nil
		order.state = "follow"
		if spot and flat(b.position, spot) > 4 and not b.stuck then
			order.move = spot
			order.pace = if flat(b.position, spot) > 14 then "jog" else "walk"
			return order
		end
		lookAround(m, w, b, order)
		return order
	end
	if leader ~= m and leader ~= nil then
		-- Whoever leads has stopped: spread out and keep watch.
		local at = Squad.where(m.squad, leader)
		if at and leader.patrolTo == nil and (w.now < leader.restTill or w.now - leader.idleAt < 1) then
			local order = standing(m, w, b, at, true)
			if order then
				return order
			end
		end
		m.lets = at ~= nil and passes(m, b, leader, at)
		if at and m.lets then
			m.beside = nil
			if m.post and w.now < m.post.till and flat(m.post.at, b.position) <= 2 then
				return standing(m, w, b, at, true) or order
			end
			m.post = nil
			order.state = "follow"
			lookAround(m, w, b, order)
			return order
		end
		-- Only a step or two further: the place they picked is still a good one.
		if m.post and (at == nil or flat(m.post.at, at) > LEAVES) then
			m.post = nil
		end
		local place, on, facing = Squad.place(m.squad, m)
		if place then
			local distance = flat(b.position, place)
			if distance < 40 and along(m, w, b, leader, place, facing, order) then
				return order
			end
			-- Too far ahead of somebody who walks: waits, and doesn't go back for it.
			if distance > (if leader.patrolTo then WAITS else 6) and not b.stuck then
				local spot = room(w, place, on, true)
				order.state = "follow"
				order.move = spot
				order.pace = if distance > 30 then "jog" else "walk"
				if spot then
					return order
				end
			end
			order.state = "follow"
			lookAround(m, w, b, order)
			return order
		end
	end
	if w.now < m.restTill then
		if not idles(m, w, b, order) then
			lookAround(m, w, b, order)
		end
		return order
	end
	local to = m.patrolTo
	if to == nil and Outings.start(m, w, b) then
		return Outings.step(m, w, b) or order
	end
	if to == nil then
		m.patrolTo = w.patrol()
	elseif flat(b.position, to) <= ARRIVE or b.stuck then
		m.patrolTo = nil
		m.restTill = w.now + between(w, 4, 18)
	end
	order.move = m.patrolTo
	if to or m.patrolTo then
		m.pause = nil
		local facing = Squad.facing(m.squad, m)
		if facing and #m.squad.members > 1 then
			-- The second one walks on the right of the first.
			strolls(m, w, b, order, facing, -1)
		end
	else
		idles(m, w, b, order) -- nowhere to go
	end
	return order
end

function Quiet.calm(m: Mind, w: World, b: Body): Order
	local order = calm(m, w, b)
	if m.kind.ward then
		Rollcall.answers(m, w, order)
	end
	return order
end

return Quiet
