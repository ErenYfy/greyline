--!strict
-- How the Foreman keeps his shift together while nothing is wrong. One of his
-- guards walks the yard by himself. Every minute or two the Foreman goes to the
-- piece of rail that hangs there (tag `Iron`) and strikes it three times; every
-- guard answers with a knock. When one of them is dead and nobody has found him,
-- an answer is missing: he strikes again, fast, all their lamps go out and they
-- come looking. The iron carries through half the town, so whoever is out there
-- knows early that he is in, where, and how long until the next time. The first
-- time they fight anybody, one of them runs there and strikes it like mad.
-- Players can strike it too. The guard out there knocks as if it was the Foreman
-- and gives himself away; then he goes there himself with only the guard at his
-- side, and the others stay. The second time they know: all his men come, on edge, and
-- he stays. After that nobody falls for it.
local Memory = require("./Memory")
local Squad = require("./Squad")
local Thoughts = require("./Thoughts")

type World = Thoughts.World
type Body = Thoughts.Body
type Order = Thoughts.Order
type Mind = Thoughts.Mind
type Haunt = Thoughts.Haunt

local flat, plain, about, between, leashed =
	Thoughts.flat, Thoughts.plain, Thoughts.about, Thoughts.between, Thoughts.leashed

export type Roll = {
	iron: Haunt?, -- the one he is at or on his way to
	next: number,
	phase: "off" | "go" | "strike" | "listen" | "again",
	till: number,
	strokes: number, -- left
	beat: number, -- when the next one falls
	spot: Vector3?, -- where he stands for it
	heard: { [any]: boolean }, -- who has answered
	at: number, -- when he last thought of it
	missed: number, -- how many of the dead he knows of by now
	bell: Bell?,
	lure: Lure?,
	tricks: number, -- how often somebody else struck it
	struckAt: number, -- when that was
}

-- Somebody else struck the iron.
type Lure = {
	iron: Haunt,
	since: number,
	sent: boolean, -- the others are on their way
	spot: Vector3?, -- where he goes himself
	there: number?, -- since when he is
	turn: number?, -- how often he has looked another way
	look: Vector3?,
}

-- The alarm of the first fight.
type Bell = {
	at: number, -- not before
	runner: any?,
	till: number, -- the time the runner has
	iron: Haunt?,
	spot: Vector3?,
	strokes: number,
	beat: number,
	failed: { [any]: boolean }, -- who couldn't get there
	done: boolean,
}

type Beat = { to: Vector3, angle: number, till: number, rest: number? }

local Rollcall = {}

Rollcall.STROKES = 3
Rollcall.FAST = 5 -- when somebody is missing
local FIRST_FROM, FIRST_TO = 12, 30 -- seconds into the raid
local AGAIN_FROM, AGAIN_TO = 75, 110
local LATER = 45 -- after anything that was wrong
local GAP = 3 -- seconds of something else after which he starts over
local LATE = 40 -- seconds he may take to get there
local BEAT, QUICK = 1.5, 1 -- seconds from one stroke to the next
local LISTEN = 6 -- seconds he waits for the answers
local ANSWERS = 1.1 -- seconds from one answer to the next
local REACH = 90 -- studs he walks to an iron
local FRONT = 3.1 -- studs he stands from it
local ROUGHLY = 14 -- studs he may be wrong about where the missing one is
local EDGE = 90 -- seconds they stay on edge then

local HEARS = 170 -- studs from the iron he knows at once that it wasn't him
local SAME = 25 -- seconds without a stroke after which it counts as another try
local HARK = 2.6 -- seconds he stands and listens
local COMES = 45 -- seconds he may take
local LOOKS = 9 -- seconds he looks round there
local TURN, OPEN = 137, 20 -- degrees from one look to the next, and studs there must be to see
local OUTSIDE = 30 -- studs from him: too far away to see that he isn't at the iron
local REPLY = 1.3 -- seconds until that one knocks
local FALLS = 2 -- tries they fall for

local BELL = 5 -- strokes in the first fight,
local MAD = 0.75 -- and seconds between them
local RUNS = 60 -- studs one of them runs there
local HOLDS = 16 -- studs: with somebody this close nobody turns to the iron
local GIVES = 15 -- seconds the runner has
local BUSY, SELF = 12, 10 -- studs further it counts for who sees somebody, and for the Foreman

local MANY = 3 -- of them, or nobody goes alone
local NEAR, OUT = 42, 68 -- studs from the Foreman's place to where the lone one walks
local TURN_FROM, TURN_TO = 45, 100 -- degrees further round it goes each time
local TRIES = 6
local LEG = 35 -- seconds for one leg
local REST_FROM, REST_TO = 4, 11

local function rollOf(m: Mind, w: World): Roll
	local roll = m.squad.roll :: Roll?
	if roll == nil then
		local new: Roll = {
			iron = nil,
			next = w.now + between(w, FIRST_FROM, FIRST_TO),
			phase = "off",
			till = 0,
			strokes = 0,
			beat = 0,
			spot = nil,
			heard = {},
			at = w.now,
			missed = 0,
			bell = nil,
			lure = nil,
			tricks = 0,
			struckAt = -math.huge,
		}
		m.squad.roll = new
		return new
	end
	return roll
end

local function nearest(w: World, m: Mind, at: Vector3): Haunt?
	local best, least = nil, math.huge
	for _, haunt in if w.haunts then w.haunts(at, REACH) else {} do
		local away = flat(haunt.at, at)
		if haunt.kind == "iron" and away < least and not leashed(m, haunt.at) then
			best, least = haunt, away
		end
	end
	return best
end

-- Nobody answered for the one who is dead out there. Everybody but the guard at
-- his side goes to where he was last seen.
local function missing(m: Mind, w: World, roll: Roll)
	local squad = m.squad
	roll.missed = #squad.dead
	local at = about(w, squad.dead[#squad.dead], ROUGHLY)
	local shield = Squad.shieldOf(squad, m)
	for _, member in squad.members do
		local mind = member.mind :: Mind
		mind.wary = math.max(mind.wary, w.now + EDGE)
		if mind ~= m and mind ~= shield then
			Memory.hear(mind.memory, nil, at, 0.8, w.now)
		end
	end
	Squad.alarm(squad, w.now)
end

-- Somebody struck the iron at `at`, and it was none of them.
function Rollcall.struck(m: Mind, w: World, here: Vector3, at: Vector3)
	if m.kind.nature ~= "shift" or flat(here, at) > HEARS then
		return
	end
	local roll = rollOf(m, w)
	local again = w.now - roll.struckAt < SAME
	roll.struckAt = w.now
	if again or Squad.alarmed(m.squad, w.now) then
		return
	end
	local iron: Haunt? = nil
	for _, haunt in if w.haunts then w.haunts(at, SAME) else {} do
		if haunt.kind == "iron" then
			iron = haunt
		end
	end
	if iron == nil or leashed(m, iron.at) then
		return
	end
	roll.tricks += 1
	if roll.tricks > FALLS then
		for _, member in m.squad.members do
			member.mind.wary = math.max(member.mind.wary, w.now + EDGE)
		end
		return
	end
	roll.lure = { iron = iron, since = w.now, sent = false, spot = nil, there = nil, turn = nil, look = nil }
end

-- The first way from `eye`, from `angle` degrees on, in which there is something to see.
local function view(w: World, eye: Vector3, angle: number): Vector3?
	for i = 0, 7 do
		local way = math.rad(angle + i * 45)
		local to = eye + Vector3.new(math.cos(way), 0, math.sin(way)) * OPEN
		if w.clear(eye, to) then
			return to
		end
	end
	return nil
end

-- He hears his own iron: stands still, then goes to see who that is.
local function lured(m: Mind, w: World, b: Body, roll: Roll, lure: Lure): Order?
	local squad, iron = m.squad, lure.iron
	local past = w.now - lure.since
	if Squad.alarmed(squad, w.now) or (past > COMES and not lure.sent) then
		roll.lure = nil -- something else came up
		return nil
	end
	m.patrolTo, m.pause, m.post = nil, nil, nil
	roll.at, roll.phase, roll.next = w.now, "off", math.max(roll.next, w.now + LATER)
	local order = plain("post")
	order.look = iron.at + Vector3.new(0, iron.high, 0)
	if past < HARK then
		return order
	end
	if not lure.sent then
		lure.sent = true
		local shield = Squad.shieldOf(squad, m)
		for _, member in squad.members do
			local mind = member.mind :: Mind
			if roll.tricks > 1 and mind ~= m and mind ~= shield then
				mind.wary = math.max(mind.wary, w.now + EDGE)
				Memory.hear(mind.memory, nil, iron.at, 0.6, w.now)
			end
		end
		local way = iron.way or Vector3.zAxis
		lure.spot = w.ground(iron.at + way * FRONT) or w.ground(iron.at - way * FRONT)
	end
	local spot = lure.spot
	if roll.tricks > 1 or spot == nil or (past > COMES and lure.there == nil) then
		roll.lure = nil
		return nil
	end
	order.state = "check"
	local there = lure.there
	if there == nil then
		if flat(spot, b.position) > 1.5 and not b.stuck then
			order.move = spot
			if flat(spot, b.position) > 12 then
				order.look = nil
			end
			return order
		end
		there = w.now
		lure.there = there
	end
	assert(there, "never got there")
	if w.now - there > LOOKS then
		roll.lure = nil
		return nil
	end
	-- First at the iron, then one way after the other, never into a wall.
	local turn = math.floor((w.now - there) / 1.8)
	if turn > 0 then
		if lure.turn ~= turn then
			lure.turn = turn
			lure.look = view(w, b.position + Vector3.new(0, 4, 0), turn * TURN)
		end
		order.look = lure.look or order.look
	end
	return order
end

local function strikes(m: Mind, w: World, b: Body): Order?
	local squad = m.squad
	local roll = rollOf(m, w)
	if #squad.dead < roll.missed then
		roll.missed = #squad.dead -- found him
	end
	local away = w.now - roll.at > GAP and roll.phase ~= "off"
	roll.at = w.now
	if away or w.now < m.wary or Squad.alarmed(squad, w.now) then
		roll.phase, roll.next = "off", math.max(roll.next, w.now + LATER)
		return nil
	end
	if roll.phase == "off" then
		if w.now < roll.next then
			return nil
		end
		local iron = nearest(w, m, b.position)
		local way = iron and iron.way or Vector3.zAxis
		local spot = iron and (w.ground(iron.at + way * FRONT) or w.ground(iron.at - way * FRONT))
		if iron == nil or spot == nil then
			roll.next = w.now + AGAIN_TO
			return nil
		end
		roll.iron, roll.spot = iron, spot
		roll.phase, roll.till = "go", w.now + LATE
	end
	local iron, spot = roll.iron, roll.spot
	assert(iron and spot, "nothing to strike")
	local order = plain("patrol")
	m.patrolTo, m.pause, m.post = nil, nil, nil
	order.look = iron.at + Vector3.new(0, iron.high, 0)
	if roll.phase == "go" then
		if flat(spot, b.position) > 1 and not b.stuck and w.now < roll.till then
			order.move = spot
			if flat(spot, b.position) > 5 then
				order.look = nil
			end
			return order
		elseif flat(spot, b.position) > 3 then
			roll.phase, roll.next = "off", w.now + AGAIN_TO -- can't get there
			return nil
		end
		roll.phase, roll.strokes, roll.beat = "strike", Rollcall.STROKES, w.now + 0.9
	end
	order.state = "post"
	if roll.phase == "strike" then
		order.idle = "strike"
		if w.now >= roll.beat then
			roll.strokes -= 1
			roll.beat = w.now + BEAT
			order.strikes = iron.at
			if roll.strokes <= 0 then
				roll.phase, roll.till, roll.heard = "listen", w.now + LISTEN + BEAT, {}
			end
		end
		return order
	end
	-- Turns to where they should be and waits for the knocks.
	if w.now > roll.beat then
		order.look = b.position + (iron.way or Vector3.zAxis) * -30 + Vector3.new(0, 4, 0)
	end
	if w.now >= roll.till then
		if #squad.dead > roll.missed then
			if roll.strokes <= 0 then
				roll.strokes, roll.beat = Rollcall.FAST, w.now + 0.4
				roll.till = w.now + Rollcall.FAST * QUICK + 0.4
				roll.phase = "again"
			end
		else
			roll.phase, roll.next = "off", w.now + between(w, AGAIN_FROM, AGAIN_TO)
		end
	end
	return order
end

-- Fast strokes, then dark.
local function again(m: Mind, w: World, roll: Roll): Order
	local order = plain("post")
	local iron = roll.iron :: Haunt
	order.look = iron.at + Vector3.new(0, iron.high, 0)
	order.idle, order.hurries = "strike", true
	if w.now >= roll.beat and roll.strokes > 0 then
		roll.strokes -= 1
		roll.beat = w.now + QUICK
		order.strikes = iron.at
	elseif roll.strokes <= 0 and w.now >= roll.beat then
		roll.phase, roll.next = "off", w.now + between(w, AGAIN_FROM, AGAIN_TO)
		missing(m, w, roll)
	end
	return order
end

-- Who of them has the shortest way to the iron, or nobody.
local function runner(m: Mind, bell: Bell): any?
	local iron = bell.iron
	if iron == nil then
		return nil
	end
	local best, least = nil, RUNS
	for _, member in m.squad.members do
		local mind = member.mind :: Mind
		local away = flat(member.position, iron.at)
		local threat = Memory.worst(mind.memory, member.position)
		if threat and threat.visible then
			away += BUSY
		end
		if mind.kind.nature == "shift" then
			away += SELF
		end
		if away < least and not bell.failed[mind] then
			best, least = mind, away
		end
	end
	return best
end

-- Once in every raid: they know of somebody, and one runs to the iron. Whoever
-- is out there hears that they are awake, and where the one who strikes stands.
function Rollcall.alarm(m: Mind, w: World, b: Body, threat: Memory.Contact?): Order?
	if m.kind.nature ~= "shift" and m.kind.ward == nil then
		return nil
	end
	local roll = rollOf(m, w)
	local bell = roll.bell
	if bell and bell.done then
		return nil
	elseif bell == nil then
		if threat or Squad.alarmed(m.squad, w.now) then
			local new: Bell = {
				at = w.now + between(w, 1, 3),
				runner = nil,
				till = 0,
				iron = nearest(w, m, b.position),
				spot = nil,
				strokes = BELL,
				beat = 0,
				failed = {},
				done = roll.missed > 0, -- everybody knows already
			}
			roll.bell = new
		end
		return nil
	end
	if w.now < bell.at then
		return nil
	end
	if bell.runner == nil or Squad.index(m.squad, bell.runner) == 0 or w.now > bell.till then
		if bell.runner then
			bell.failed[bell.runner] = true
		end
		bell.at = w.now + 1.5 -- asks again in a moment
		bell.iron = bell.iron or nearest(w, m, b.position)
		bell.runner, bell.till, bell.spot = runner(m, bell), w.now + GIVES, nil
	end
	local iron = bell.iron
	if bell.runner ~= m or iron == nil then
		return nil
	end
	bell.at = w.now
	if threat and threat.visible and flat(threat.position, b.position) < HOLDS and bell.beat == 0 then
		return nil -- has other things to do; the time runs on
	end
	local way = iron.way or Vector3.zAxis
	local spot = bell.spot or w.ground(iron.at + way * FRONT) or w.ground(iron.at - way * FRONT)
	if spot == nil then
		bell.till = 0
		return nil
	end
	bell.spot = spot
	m.fight, m.search, m.patrolTo, m.pause, m.post = nil, nil, nil, nil, nil
	Squad.stopFlanking(m.squad, m)
	if flat(spot, b.position) > 1.2 and bell.beat == 0 then
		if b.stuck then
			bell.till = 0
		end
		local order = plain("cover")
		order.move, order.pace = spot, "run"
		return order
	end
	if bell.beat == 0 then
		bell.beat = w.now + 0.4
		bell.till = w.now + BELL * MAD + 3
	end
	local order = plain("post")
	order.look = iron.at + Vector3.new(0, iron.high, 0)
	order.idle, order.hurries = "strike", true
	if w.now >= bell.beat then
		bell.strokes -= 1
		bell.beat = w.now + MAD
		order.strikes = iron.at
		if bell.strokes <= 0 then
			bell.done = true
			roll.phase, roll.next = "off", w.now + LATER
			Squad.alarm(m.squad, w.now)
		end
	end
	return order
end

-- A knock on his own gun, one after the other.
local function answers(m: Mind, w: World, order: Order)
	local roll = m.squad.roll :: Roll?
	local lure = roll and roll.lure
	if roll and lure and roll.tricks == 1 and not lure.sent and not roll.heard[lure] then
		local boss = Squad.one(m.squad, m.kind.ward :: string)
		local he, own = boss and Squad.where(m.squad, boss), Squad.where(m.squad, m)
		if he and own and flat(he, own) > OUTSIDE and w.now - lure.since >= REPLY then
			roll.heard[lure] = true
			order.say = "here"
		end
		return
	end
	if roll == nil or roll.phase ~= "listen" or roll.heard[m] then
		return
	end
	local index = Squad.index(m.squad, m)
	if w.now >= roll.beat + (index - 2) * ANSWERS then
		roll.heard[m] = true
		order.say = "here"
	end
end

-- The guard who walks alone: always the last of them, as long as nobody is missing.
function Rollcall.alone(squad: Squad.Squad, mind: any): boolean
	local count = #squad.members
	return count >= MANY
		and count == squad.most
		and squad.members[count].mind == mind
		and mind.kind.ward ~= nil
end

local function walks(m: Mind, w: World, b: Body, boss: Mind): Order?
	local beat = m.beat
	if beat == nil or b.stuck or w.now >= beat.till then
		local angle = if beat then beat.angle else w.random() * 360
		local to: Vector3? = nil
		for _ = 1, TRIES do
			angle += between(w, TURN_FROM, TURN_TO)
			local out = Vector3.new(math.cos(math.rad(angle)), 0, math.sin(math.rad(angle)))
			to = w.ground(boss.home + out * between(w, NEAR, OUT))
			if to and not leashed(m, to) then
				break
			end
		end
		if to == nil then
			return nil
		end
		local new: Beat = { to = to, angle = angle, till = w.now + LEG, rest = nil }
		m.beat, beat = new, new
	end
	assert(beat, "no way to walk")
	local order = plain("patrol")
	if flat(beat.to, b.position) > Thoughts.ARRIVE then
		order.move = beat.to
		return order
	end
	local rest = beat.rest
	if rest == nil then
		rest = w.now + between(w, REST_FROM, REST_TO)
		beat.rest = rest
		beat.till = rest
	end
	order.state = "post"
	return order
end

-- What this one does of it, or nil for what everybody does in peace.
function Rollcall.step(m: Mind, w: World, b: Body): Order?
	if m.kind.nature == "shift" then
		local roll = m.squad.roll :: Roll?
		local lure = roll and roll.lure
		if roll and lure then
			local order = lured(m, w, b, roll, lure)
			if order then
				return order
			end
		end
		if roll and roll.phase == "again" and not Squad.alarmed(m.squad, w.now) then
			return again(m, w, roll)
		end
		return strikes(m, w, b)
	elseif m.kind.ward == nil then
		return nil
	end
	local boss = Squad.one(m.squad, m.kind.ward)
	local roll = m.squad.roll :: Roll?
	if boss and roll and roll.lure and roll.tricks == 1 and Squad.shieldOf(m.squad, boss) ~= m then
		return plain("post") -- stays where he is until they are back
	end
	if boss and Rollcall.alone(m.squad, m) then
		return walks(m, w, b, boss)
	end
	return nil
end

Rollcall.answers = answers

return Rollcall
