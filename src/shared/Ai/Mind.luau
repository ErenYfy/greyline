--!strict
-- What an enemy decides to do. It knows only what its Memory holds, asks the
-- map through World, and answers with an Order. The server carries orders out
-- in Roblox; the tests carry them out in a small made-up world.
local Apart = require("./Apart")
local Fights = require("./Fights")
local Instincts = require("./Instincts")
local Kinds = require("./Kinds")
local Memory = require("./Memory")
local Natures = require("./Natures")
local Pinned = require("./Pinned")
local Quiet = require("./Quiet")
local Rollcall = require("./Rollcall")
local Tells = require("./Tells")
local Squad = require("./Squad")
local Thoughts = require("./Thoughts")

local flat, plain, about = Thoughts.flat, Thoughts.plain, Thoughts.about
local REACH = Thoughts.REACH

export type World = Thoughts.World
export type Body = Thoughts.Body
export type Pace = Thoughts.Pace
export type Throw = Thoughts.Throw
export type Words = Thoughts.Words
export type Order = Thoughts.Order
export type Mind = Thoughts.Mind

local Mind = {}

local NOTICE = 0.35 -- seconds until it understands what just landed there
local OWN_BLAST = 42 -- studs
local DUD = 5 -- seconds it stays away from one that never goes off
local FIGHT = 25 -- seconds without a round until it is over
local WAKES = 0.3 -- how loud a noise has to arrive to wake somebody
local DROWSY = 0.6 -- and how much of it they really heard
local UP, AWAKE = 0.6, 1.7 -- seconds to get up from the ground, and out of sleep
local SEATED = 0.5 -- seconds after which nobody sits there any more
local DAZZLED, FLAMES = 5, 0.45 -- seconds after a look into a fire, and how well they see the dark then
local BRIGHT, MUFFLED = 400, 25 -- a louder shot flashes, a quiet one only shows this near
local BLAST = 48 -- studs from a grenade at which it runs

function Mind.asleep(m: Mind, now: number): boolean
	return m.seat == "sleep" and now - m.seatAt < SEATED
end

function Mind.new(kind: Kinds.Kind, home: Vector3, squad: Squad.Squad, character: Kinds.Character?): Mind
	local m: Mind = {
		kind = kind,
		character = character or Kinds.character(kind),
		home = home,
		memory = Memory.new(),
		squad = squad,
		fight = nil,
		search = nil,
		running = nil,
		runTill = 0,
		broken = nil,
		tested = false,
		bomb = nil,
		flashedFor = nil,
		hurtAt = -math.huge,
		wary = 0,
		shouted = -math.huge,
		does = nil,
		pressed = 0,
		gives = nil,
		nextGive = 0,
		nextCreep = 0,
		blocked = false,
		aside = nil,
		nextAside = 0,
		patrolTo = nil,
		restTill = 0,
		lane = Squad.lane(squad),
		glance = nil,
		glanceTill = 0,
		post = nil,
		listened = -math.huge,
		charge = nil,
		litAt = nil,
		screened = -math.huge,
		slip = nil,
		nextSlip = 0,
		calls = kind.calls,
		nextCall = 0,
		rage = false,
		toll = nil,
		body = nil,
		nextBody = 0,
		fallen = nil,
		shock = nil,
		seat = nil,
		seatAt = -math.huge,
		rise = 0,
		gazed = -math.huge,
		frozen = false,
		fury = 0,
		low = 0,
		left = false,
		firedAt = -math.huge,
		shotAt = -math.huge,
		loads = false,
		needs = 0,
		pause = nil,
		nextPause = 0,
		idleAt = -math.huge,
		aim = nil,
		stalk = nil,
		pinned = nil,
		beat = nil,
	}
	Squad.join(squad, m)
	return m
end

-- Hit by a bullet. It can tell roughly which way it came from.
function Mind.hurt(m: Mind, w: World, by: any?, from: Vector3?, at: Vector3)
	m.hurtAt = w.now
	m.wary = w.now + 60
	if by ~= nil and from ~= nil then
		Memory.told(m.memory, by, about(w, from, 2 + 0.12 * flat(from, at)), w.now)
		Instincts.shotAt(m, w, from)
	end
	local f = m.fight
	if f and f.spot and f.phase ~= "go" then
		-- Hit while it was down behind something: they have come round.
		f.hits += if f.phase == "hide" then 2 else 1
	end
end

-- A noise, or a bullet going past. `position` is already a guess.
function Mind.hear(
	m: Mind,
	w: World,
	who: any?,
	position: Vector3,
	weight: number,
	at: Vector3,
	most: number? -- studs it goes for it on a small map
)
	if Mind.asleep(m, w.now) then
		if weight < WAKES then
			return
		end
		weight *= DROWSY
	end
	if flat(position, at) <= math.min(m.kind.curious, most or math.huge) then
		Memory.hear(m.memory, who, position, weight, w.now)
	end
	m.wary = math.max(m.wary, w.now + 20)
end

-- A shot in the dark: whoever looks that way sees the flash, and knows where it was.
-- One out of a suppressor hardly shows.
function Mind.flash(
	m: Mind,
	now: number,
	who: any,
	at: Vector3,
	eye: Vector3,
	look: Vector3,
	loudness: number
)
	local offset = at - eye
	local far = offset.Magnitude
	if far < 1 or Mind.asleep(m, now) or loudness < BRIGHT and far > MUFFLED then
		return
	end
	local off = math.deg(math.acos(math.clamp(look.Unit:Dot(offset / far), -1, 1)))
	if off <= m.kind.eyes.angle / 2 then
		Memory.told(m.memory, who, at, now)
		m.memory.contacts[who].flashAt = now
		m.wary = now + 60
	end
end

-- A bullet cracked past without hitting.
function Mind.nearMiss(m: Mind, w: World, who: any?, from: Vector3, at: Vector3)
	m.hurtAt = math.max(m.hurtAt, w.now - 1)
	m.wary = w.now + 60
	Memory.hear(m.memory, who, about(w, from, 4 + 0.2 * flat(from, at)), 1, w.now)
	Instincts.shotAt(m, w, from)
	Pinned.shot(m, w, from, at)
	local f = m.fight
	if f and f.phase == "peek" and w.random() < m.character.flinches then
		f.till = w.now -- back down
	end
end

-- A live grenade it can see, on every look. A new one takes a moment to sink in.
function Mind.grenade(m: Mind, w: World, position: Vector3, at: Vector3)
	if flat(position, at) > BLAST then
		return
	end
	local bomb = m.bomb
	if bomb == nil then
		m.bomb = { position = position, since = w.now, to = nil }
		m.wary = w.now + 60
		return
	end
	if flat(bomb.position, position) > 6 then
		bomb.to = nil -- it rolled on
	end
	bomb.position = position
end

-- One went off at `at`. Whatever it was running from is over, if it was that one.
function Mind.bang(m: Mind, at: Vector3)
	if m.bomb and flat(m.bomb.position, at) < 15 then
		m.bomb = nil
	end
end

---------------------------------------------------------------------------

-- Whoever sat on the ground when something happened has to get up first.
local function rises(m: Mind, w: World, threat: Memory.Contact?): Order?
	local seat = m.seat
	if seat and w.now - m.seatAt >= SEATED then
		m.seat = nil
	elseif seat then
		local hunch = Memory.hunch(m.memory)
		local lead = Memory.freshLead(m.memory, w.now)
		if
			not (
				threat
				or hunch
				or lead
				or m.bomb
				or m.fallen
				or Squad.alarmed(m.squad, w.now)
				or w.now - m.hurtAt < 1
			)
		then
			return nil
		end
		m.seat = nil
		m.rise = w.now + (if seat == "sleep" then AWAKE else UP) * (0.8 + 0.4 * w.random())
	end
	if w.now >= m.rise then
		return nil
	end
	local order = plain("rise")
	order.crouch = true
	return order
end

local function decide(m: Mind, w: World, b: Body): Order
	Squad.update(m.squad, m, b.position, w.now)
	local threat = Memory.worst(m.memory, b.position)
	local up = rises(m, w, threat)
	if up then
		return up
	end
	local bomb = m.bomb
	if bomb and w.now - bomb.since > DUD then
		m.bomb, bomb = nil, nil
	end
	if bomb and w.now - bomb.since >= NOTICE then
		m.fight = nil
		Squad.stopFlanking(m.squad, m)
		local order = Instincts.dodge(w, b, bomb)
		if not bomb.told then
			bomb.told, order.say = true, "bomb"
			Squad.warn(m.squad, m, bomb.position, w.now)
		end
		return order
	end
	if b.blind then
		return Instincts.blinded(m, w, b, threat)
	end
	local lost = Instincts.losingIt(m, w, b, threat)
	if lost then
		return lost
	end
	local startled = Instincts.startled(m, w, b, threat)
	if startled then
		return startled
	end
	if Instincts.wantsOut(m, w, b, threat) then
		local order = Instincts.getAway(m, w, b, threat)
		-- Cornered with nowhere to run: goes on fighting, that keeps it moving.
		local cornered = m.running == nil and threat and threat.visible and b.rounds > 0 and not b.healing
		if not cornered then
			m.fight = nil
			Squad.stopFlanking(m.squad, m)
			return order
		end
	else
		m.running = nil
	end
	local rings = Rollcall.alarm(m, w, b, threat)
	if rings then
		return rings
	end
	if threat then
		return Fights.fighting(m, w, b, threat)
	end
	m.fight = nil
	local lead = Memory.freshLead(m.memory, w.now)
	local hides = lead and not m.kind.ward and Pinned.order(m, w, b, lead) or nil
	local hunch = Memory.hunch(m.memory)
	if hunch and not (hides and Pinned.hurries(m)) then
		-- Something's there. Stand still and stare until it's sure.
		if not hunch.visible then
			Memory.hear(m.memory, nil, hunch.position, 0.2, w.now)
			Memory.forget(m.memory, hunch.who)
		end
		local order = plain("stare")
		order.look = hunch.position + REACH
		return order
	end
	if lead then
		m.search = nil
		return hides or Natures.stay(m, w, b, lead.position) or Quiet.checking(m, w, b, lead)
	end
	if m.search then
		return Quiet.searching(m, w, b, m.search)
	end
	return Quiet.calm(m, w, b)
end

local QUIET = Tells.QUIET

function Mind.think(m: Mind, w: World, b: Body): Order
	local stuck = b.stuck
	b.stuck = stuck or m.blocked
	local order = decide(m, w, b)
	b.stuck = stuck
	if Memory.worst(m.memory, b.position) or (Squad.alarmed(m.squad, w.now) and not QUIET[order.state]) then
		Squad.alarm(m.squad, w.now)
	elseif not Squad.alarmed(m.squad, w.now) and m.kind.nature == "shift" then
		m.charge = nil -- the next fight starts from the beginning
	end
	if order.target then
		m.firedAt = w.now
	end
	m.loads = b.reloading
	if b.reloading or b.healing or order.state == "retreat" then
		m.needs = w.now + 1
	end
	if not QUIET[order.state] then
		m.pause = nil
	end
	order.dark = Natures.dark(m, w.now) or order.state == "rise" -- no light before the gun is up
	if m.rage and m.charge == nil then
		m.charge = { on = true, till = math.huge }
		order.say = "rage"
	end
	if not b.armed then
		order.target, order.blind, order.reload = nil, false, false
	end
	-- Nobody walks into what a friend has thrown.
	local blast, goal = m.squad.blast, order.move
	if blast and goal and w.now < blast.till and order.state ~= "dodge" then
		local ends = flat(goal, blast.at)
		if ends < OWN_BLAST and ends < flat(b.position, blast.at) then
			order.move = nil
		end
	end
	m.does = order.state
	Apart.step(m, w, b, order)
	Tells.step(m, w, order)
	return order
end

-- What came of an order to throw. `bang` is where it will go off, nil when there
-- was no way to get it there.
function Mind.threw(m: Mind, w: World, throw: Throw, bang: Vector3?)
	if bang == nil then
		m.squad.nextThrow = math.max(m.squad.nextThrow, w.now + 3)
		return
	end
	Squad.threw(m.squad, w.now, if throw.sort == "frag" then bang else nil)
	local f = m.fight
	if throw.sort == "flash" and f then
		m.flashedFor = f.who
	end
end

-- Someone died at this place. Only some care.
Mind.toll = Natures.toll

-- The body it was busy with is searched.
Mind.searched = Natures.searched

-- Called over the radio: someone is there.
function Mind.sent(m: Mind, w: World, to: Vector3)
	m.wary = w.now + 60
	Memory.hear(m.memory, nil, to, 1, w.now)
end

-- Somebody struck the hanging rail, and it wasn't one of them.
Mind.struck = Rollcall.struck

-- Others are at it somewhere. It keeps its eyes open and stays where it is.
function Mind.listens(m: Mind, now: number)
	m.wary = math.max(m.wary, now + 20)
end

-- Has somewhere to be: goes there as soon as nothing else is the matter.
function Mind.seek(m: Mind, now: number, to: Vector3)
	m.squad.holds, m.squad.nextOuting = false, now + 30
	m.patrolTo, m.restTill = to, 0
end

-- The last one of his people goes along with others.
function Mind.joins(m: Mind, squad: Squad.Squad)
	Squad.leave(m.squad, m)
	m.squad = squad
	m.patrolTo, m.post, m.body = nil, nil, nil
	Squad.join(squad, m)
	m.lane = Squad.lane(squad)
end

-- On edge it notices people sooner.
function Mind.sharpness(m: Mind, now: number): number
	if Mind.asleep(m, now) then
		return 0
	end
	local eyes = if now - m.gazed < DAZZLED then FLAMES else 1
	return (if now < m.wary then 1.6 else 1) * eyes
end

-- Rounds have gone either way between them and somebody: nobody is surprised any
-- more, and nobody gets a warning.
function Mind.inFight(m: Mind, now: number): boolean
	for _, member in m.squad.members do
		local mind = member.mind
		if now - math.max(mind.hurtAt, mind.shotAt) < FIGHT then
			return true
		end
	end
	return false
end

-- It died.
function Mind.leave(m: Mind)
	local at = Squad.where(m.squad, m)
	Squad.leave(m.squad, m)
	if at then
		Squad.lost(m.squad, at)
	end
	for _, member in m.squad.members do
		local other = member.mind :: Mind
		if other.kind.kin == m.kind.id then
			other.rage, other.charge = true, nil
		end
	end
end

return Mind
