--!strict
-- What an enemy does before it thinks: runs from a grenade, freezes, gives up,
-- can't take its eyes off a dead friend, gets away to patch itself up.
local Cover = require("./Cover")
local Memory = require("./Memory")
local Squad = require("./Squad")
local Thoughts = require("./Thoughts")

type World = Thoughts.World
type Body = Thoughts.Body
type Order = Thoughts.Order
type Mind = Thoughts.Mind
type Bomb = Thoughts.Bomb
type Broken = Thoughts.Broken

local flat, plain, about, between = Thoughts.flat, Thoughts.plain, Thoughts.about, Thoughts.between
local REACH, ARRIVE = Thoughts.REACH, Thoughts.ARRIVE

local Instincts = {}

local HANDS_UP = 45 -- studs: from further away it runs instead of giving up
local SAFE = 70 -- studs from the last place it knows of someone
local WITNESS, BESIDE = 100, 22 -- studs from which it sees a friend die, and from which it needs no eyes
local FIND = 32 -- studs at which it notices a dead friend lying there
local TOLD = 95 -- studs the shout about that carries
local FRESH = 4 -- seconds a fight is new

-- Behind something the blast can't get through, or simply as far as it can.
function Instincts.dodge(w: World, b: Body, bomb: Bomb): Order
	local order = plain("dodge")
	order.pace = "run"
	if bomb.to == nil then
		local heart = bomb.position + Vector3.new(0, 1.5, 0)
		local spot = Cover.find(w, b.position, heart, 27, false, w.random(), nil)
		if spot then
			bomb.to = spot.position
		else
			local away = (b.position - bomb.position) * Vector3.new(1, 0, 1)
			away = if away.Magnitude > 0.5 then away.Unit else about(w, Vector3.zero, 1)
			local side = away:Cross(Vector3.yAxis)
			for _, way in { away, away + side * 0.8, away - side * 0.8, side, -side } do
				bomb.to = if way.Magnitude > 0.1 then w.ground(b.position + way.Unit * 32) else nil
				if bomb.to then
					break
				end
			end
		end
	end
	local to = bomb.to
	if to and flat(b.position, to) > 1.5 and not b.stuck then
		order.move = to
	else
		order.crouch = true -- as small as it gets
	end
	return order
end

-- Can't see a thing. Bold ones shoot at where someone just was.
function Instincts.blinded(m: Mind, w: World, b: Body, threat: Memory.Contact?): Order
	local order = plain("blind")
	order.crouch = true
	if threat then
		order.look = threat.position + REACH
		if m.kind.bold > 0.38 and w.now - threat.seenAt < 2 and flat(threat.position, b.position) < 80 then
			order.target, order.blind = threat, true
		end
	end
	return order
end

local RUNS = { 45, 22, 11 } -- studs it runs, as far as there is room

-- Runs until nobody is near, never shooting back.
local function flee(m: Mind, w: World, b: Body, broken: Broken, threat: Memory.Contact?): Order?
	local quiet = w.now - m.hurtAt > 6
	if
		threat == nil or (quiet and w.now - threat.seenAt > 8 and flat(threat.position, b.position) > SAFE)
	then
		if threat then
			Memory.forget(m.memory, threat.who)
		end
		m.broken = nil
		m.patrolTo, m.restTill = nil, w.now + 10
		return nil
	end
	local order = plain("flee")
	order.pace = "run"
	local to = broken.to
	if to == nil or flat(b.position, to) <= ARRIVE or b.stuck then
		broken.to = nil
		local away = (b.position - threat.position) * Vector3.new(1, 0, 1)
		away = if away.Magnitude > 0.5 then away.Unit else about(w, Vector3.zero, 1)
		local side = away:Cross(Vector3.yAxis)
		-- Where there is no going on, not back to where it came from.
		local came = broken.way
		local turn = if came then came:Dot(side) < 0 else w.random() < 0.5
		side = if turn then -side else side
		-- Another way each time, so it doesn't run into the same wall again.
		local ways = { away, away + side * 0.6, away - side * 0.6, side, -side }
		for i = 0, #ways * #RUNS - 1 do
			local way = ways[(broken.tries + i) % #ways + 1]
			local far = RUNS[i // #ways + 1] * between(w, 0.8, 1.2)
			if way.Magnitude > 0.1 then
				broken.to = w.ground(b.position + way.Unit * far)
			end
			if broken.to then
				broken.tries = if b.stuck then broken.tries + i + 1 else 0
				broken.way = way.Unit
				break
			end
		end
	end
	order.move = broken.to
	if broken.to == nil then
		order.crouch = true -- cornered
		if b.armed and b.rounds <= 0 and not b.spares and threat.visible then
			order.state, order.look = "yield", threat.position + REACH -- and nothing to shoot with
		end
	end
	return order
end

-- The last one of them, or they are too many: some go home. Asked once.
local function goesHome(m: Mind, w: World, b: Body): boolean
	if m.left or m.character.leaves <= 0 then
		return false
	end
	local against = 0
	for _, known in m.memory.contacts do
		if known.level >= Memory.SURE and w.now - known.knownAt < 15 then
			against += 1
		end
	end
	local alone = m.squad.most > 1 and #m.squad.members < 2
	if not alone and (against < #m.squad.members + 2 or b.health > 0.8) then
		return false
	end
	m.left = true
	return w.random() < m.character.leaves
end

-- Has it had enough? Once badly hurt, and once when it's the last one.
local function hadEnough(m: Mind, w: World, b: Body): boolean
	if not m.tested and b.health < m.kind.nerve then
		m.tested = true
		if w.random() < m.kind.breaks then
			return true
		end
	end
	return goesHome(m, w, b)
end

-- Some of them have had enough. Nil when this one fights on.
function Instincts.losingIt(m: Mind, w: World, b: Body, threat: Memory.Contact?): Order?
	local broken = m.broken
	if broken == nil then
		if threat == nil or m.rage or w.now < m.fury or not hadEnough(m, w, b) then
			return nil
		end
		-- Nobody gives up unhurt.
		local up = b.health < m.kind.nerve and threat.visible and flat(threat.position, b.position) < HANDS_UP
		local new: Broken =
			{ up = up, till = w.now + between(w, 5, 9), hurtAt = m.hurtAt, to = nil, tries = 0 }
		m.broken = new
		m.fight, m.search, m.running = nil, nil, nil
		Squad.stopFlanking(m.squad, m)
		if not up then
			local order = flee(m, w, b, new, threat)
			if order then
				order.say = "flee"
			end
			return order
		end
		local order = plain("yield")
		order.look, order.crouch, order.say = threat.position + REACH, true, "surrender"
		return order
	end
	if not broken.up then
		return flee(m, w, b, broken, threat)
	end
	-- Runs when they shoot anyway, look away, or let it be.
	if threat and w.now < broken.till and m.hurtAt <= broken.hurtAt and w.now - threat.seenAt < 1.5 then
		local order = plain("yield")
		order.look, order.crouch = threat.position + REACH, true
		return order
	end
	broken.up = false
	local order = flee(m, w, b, broken, threat)
	if order then
		order.say = "flee"
	end
	return order
end

-- An empty gun, nothing to load, and they see it: hands up or as far away as it
-- can get. Only some ever give up.
function Instincts.empty(m: Mind, w: World, b: Body, threat: Memory.Contact): Order?
	if m.rage or m.kind.nature == "shift" or m.kind.nature == "command" or m.kind.nature == "brother" then
		m.running, m.runTill = nil, 0 -- a boss doesn't run, he looks for something better to stand behind
		return nil
	end
	local up = m.kind.breaks > 0 and flat(threat.position, b.position) < HANDS_UP and w.random() < 0.5
	m.broken = { up = up, till = w.now + between(w, 5, 9), hurtAt = m.hurtAt, to = nil, tries = 0 }
	return Instincts.losingIt(m, w, b, threat)
end

function Instincts.wantsOut(m: Mind, w: World, b: Body, threat: Memory.Contact?): boolean
	if b.healing then
		return true
	elseif b.heals <= 0 or m.rage or w.now < m.fury then
		return false -- nothing to gain by running
	end
	local bad = b.health < m.kind.nerve or (b.bleeding and b.health < 0.75)
	-- Nobody patches a scratch while someone stands in front of them.
	return bad and not (threat ~= nil and threat.visible and flat(threat.position, b.position) < 14)
end

function Instincts.getAway(m: Mind, w: World, b: Body, threat: Memory.Contact?): Order
	local order = plain("retreat")
	if threat == nil then
		order.heal, order.crouch = true, true
		return order
	end
	local eye = threat.position + Cover.EYE
	local spot = m.running
	if w.now > m.runTill and (spot == nil or not Cover.shields(w, spot, eye)) then
		spot = Cover.find(w, b.position, eye, 40, true, w.random(), Squad.taken(m.squad, m))
		m.running = spot
		m.runTill = w.now + (if spot then 3 else 1)
	end
	local distance = flat(threat.position, b.position)
	if b.grenades.smoke and threat.visible and distance > 22 and Squad.mayThrow(m.squad, w.now) then
		-- Puts smoke between them.
		local toward = (threat.position - b.position) * Vector3.new(1, 0, 1)
		order.throw = { sort = "smoke", at = b.position + toward.Unit * math.min(18, distance * 0.5) }
	end
	if spot and flat(b.position, spot.position) > ARRIVE and not b.stuck and not b.healing then
		order.move, order.pace = spot.position, "run"
		return order
	end
	order.crouch = true
	order.look = threat.position + REACH
	if threat.visible and not b.healing then
		order.target = threat -- caught in the open: fight
	else
		order.heal = true
	end
	return order
end

---------------------------------------------------------------------------
-- Taken by surprise

-- Some have never been shot at and freeze. Once in a fight, at its start.
function Instincts.shotAt(m: Mind, w: World, from: Vector3)
	if m.frozen then
		return
	end
	m.frozen = true
	local f = m.fight
	if (f == nil or w.now - f.since < FRESH) and w.random() < m.character.freezes then
		m.shock = { till = w.now + between(w, 0.8, 1.8), look = from + REACH, dead = false }
	end
end

local function shocked(m: Mind, w: World, at: Vector3)
	m.fallen = nil
	m.wary = w.now + 90
	Squad.found(m.squad, at)
	if m.character.startled > 0 and m.broken == nil then
		local seconds = m.character.startled * between(w, 0.7, 1.4)
		m.shock = { till = w.now + seconds, look = at + REACH, dead = true }
	end
end

-- A friend died: did it see that? Else he lies there until somebody finds him.
-- True the moment it learns of it.
local function learns(m: Mind, w: World, b: Body, busy: boolean): boolean
	local eye = b.position + Cover.EYE
	local fell = m.fallen
	if fell then
		m.fallen = nil
		local distance = flat(fell, b.position)
		if distance < BESIDE or (distance < WITNESS and w.clear(eye, fell + Cover.CHEST)) then
			shocked(m, w, fell)
			return true
		end
	end
	if busy then
		return false
	end
	for _, at in m.squad.dead do
		if flat(at, b.position) < FIND and w.clear(eye, at + REACH) then
			-- Whoever did that may still be here. Everybody in earshot has a look.
			shocked(m, w, at)
			for _, member in m.squad.members do
				if flat(member.position, at) < TOLD then
					Memory.hear(member.mind.memory, nil, at, 0.6, w.now)
					member.mind.wary = math.max(member.mind.wary, w.now + 90)
				end
			end
			return true
		end
	end
	return false
end

-- It's over. What does it do about the dead friend?
local function grieves(m: Mind, w: World, threat: Memory.Contact?)
	local c, roll = m.character, w.random()
	if threat == nil then
		return
	elseif roll < c.runs then
		m.broken = { up = false, till = w.now, hurtAt = m.hurtAt, to = nil, tries = 0 }
		m.fight, m.search = nil, nil
		Squad.stopFlanking(m.squad, m)
	elseif roll < c.runs + c.raves then
		m.fury = w.now + between(w, 7, 13)
	elseif roll < c.runs + c.raves + c.hides then
		m.low = w.now + between(w, 4, 8)
	end
end

-- Can't think straight for a moment. Nil when it can.
function Instincts.startled(m: Mind, w: World, b: Body, threat: Memory.Contact?): Order?
	local new = learns(m, w, b, threat ~= nil)
	local shock = m.shock
	if shock == nil then
		return nil
	end
	if w.now >= shock.till then
		m.shock = nil
		if shock.dead then
			grieves(m, w, threat)
			if m.broken then
				local order = plain("startled")
				order.crouch, order.say = true, "flee"
				return order
			end
		end
		return nil
	end
	local order = plain("startled")
	order.look, order.crouch = shock.look, true
	order.say = if new and not m.kind.quiet then "down" else nil
	return order
end

return Instincts
