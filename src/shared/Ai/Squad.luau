--!strict
-- A few enemies who walk together, warn each other and split up in a fight.
local Memory = require("./Memory")

type Member = { mind: any, position: Vector3, facing: Vector3, trail: { Vector3 } }
type Call = { from: any, who: any, position: Vector3, at: number }

export type Squad = {
	members: { Member }, -- the first one leads
	flanker: any?,
	pusher: any?, -- goes straight in
	pushTill: number,
	radio: boolean, -- everyone hears everyone, however far away
	runner: any?, -- whose turn it is to run while the others cover
	runTill: number,
	sent: { mind: any, at: number }?, -- who was just told to go round, and when
	nextFlank: number,
	nextThrow: number,
	blast: { at: Vector3, till: number }?, -- where one of theirs goes off
	calls: { Call },
	holds: boolean, -- stays in its building instead of walking about
	shield: any?, -- the guard who stays right in front of whoever they guard
	alarmAt: number, -- when they last came to know of someone
	alarmTill: number,
	dead: { Vector3 }, -- friends nobody has found yet
	most: number, -- how many they were
	outing: any?, -- what they are doing together in peace (Outings)
	nextOuting: number,
	camps: boolean, -- spends the night at a fire or in a house (Waves.CAMPS)
	strips: boolean, -- takes along what the dead have, whoever they are
	nextThrough: number, -- when somebody may shoot through a door again
	through: any?, -- who does now
	throughTill: number,
	roll: any?, -- the Foreman counts his men (Rollcall)
	-- They come all at once, and who shoots meanwhile, from where: false once nobody has to (Natures).
	rush: { by: any, go: number, stop: number, stays: any?, from: Vector3?, shut: number? }?,
	nextRush: number,
	-- One goes round to somebody's side (Around): the way left, where they and he were, and
	-- since when he is there and sees them.
	round: {
		by: any,
		way: { Vector3 },
		at: Vector3,
		from: Vector3,
		since: number,
		till: number,
		there: number?,
		saw: number?,
		gap: number?,
	}?,
	nextRound: number,
	sort: number?, -- picks whether all of them are miners (Ai/Kit)
	tell: any?, -- what they have told each other about somebody (Tells)
}

local Squad = {}

Squad.EARSHOT = 95 -- studs a shout carries between friends
local PASS_ON = 0.6 -- seconds before friends know
local FLANK_AGAIN = 14
local WAVES = 2 -- seconds in which a friend still waves at someone who set off
local THROW_AGAIN = 13
local WARNS = 48 -- studs from the grenade
local THROWN = 5.5 -- seconds from the pin to the bang
local RUN, BREATH = 5, 0.8 -- seconds one of them may run, and until the next one does
local SPACING = 9
local PRINT, PRINTS = 3, 16 -- studs between the places somebody has walked over, and how many count
local LOST = 15 -- studs from that way at which they aren't on it any more
local BENDS = 2 -- of those, for which way it went there
local LANE = 13
local ROUND = 9 -- studs guards keep from whoever they guard
local COVERED = 1.5 -- seconds a friend's shots keep heads down
local PAIR = 70 -- studs to a friend it joins for a search
local ALARM = 6 -- seconds without a word before the lamps come on again

function Squad.new(radio: boolean?): Squad
	return {
		members = {},
		flanker = nil,
		sent = nil,
		pusher = nil,
		pushTill = 0,
		runner = nil,
		runTill = 0,
		radio = radio == true,
		nextFlank = 0,
		nextThrough = 0,
		through = nil,
		throughTill = 0,
		nextThrow = 0,
		blast = nil,
		calls = {},
		holds = false,
		shield = nil,
		alarmAt = -math.huge,
		alarmTill = -math.huge,
		dead = {},
		most = 0,
		outing = nil,
		nextOuting = 0,
		camps = false,
		strips = false,
		roll = nil,
		tell = nil,
		rush = nil,
		nextRush = 0,
		round = nil,
		nextRound = 0,
		sort = nil,
	}
end

local function find(squad: Squad, mind: any): (Member?, number)
	for i, member in squad.members do
		if member.mind == mind then
			return member, i
		end
	end
	return nil, 0
end

function Squad.join(squad: Squad, mind: any)
	table.insert(squad.members, { mind = mind, position = mind.home, facing = -Vector3.zAxis, trail = {} })
	squad.most = math.max(squad.most, #squad.members)
end

function Squad.index(squad: Squad, mind: any): number
	local _, index = find(squad, mind)
	return index
end

-- When the leader dies the next one takes over.
function Squad.leave(squad: Squad, mind: any)
	local _, index = find(squad, mind)
	if index > 0 then
		table.remove(squad.members, index)
	end
	if squad.flanker == mind then
		squad.flanker = nil
	end
	if squad.pusher == mind then
		squad.pusher = nil
	end
	if squad.runner == mind then
		squad.runner = nil
	end
	if squad.shield == mind then
		squad.shield = nil
	end
end

function Squad.leader(squad: Squad): any?
	local first = squad.members[1]
	return if first then first.mind else nil
end

-- Called on every think: where this one is, and what friends shouted.
function Squad.update(squad: Squad, mind: any, position: Vector3, now: number)
	local me = find(squad, mind)
	if me == nil then
		return
	end
	local moved = (position - me.position) * Vector3.new(1, 0, 1)
	if moved.Magnitude > 0.8 then
		me.facing = moved.Unit
		me.position = position
		local last = me.trail[#me.trail]
		if last == nil or (last - position).Magnitude > PRINT then
			table.insert(me.trail, position)
			if #me.trail > PRINTS then
				table.remove(me.trail, 1)
			end
		end
	end
	for i = #squad.calls, 1, -1 do
		if now - squad.calls[i].at > 3 then
			table.remove(squad.calls, i)
		end
	end
	for _, call in squad.calls do
		local from = find(squad, call.from)
		if call.from ~= mind and now - call.at >= PASS_ON and from then
			if squad.radio or (from.position - position).Magnitude <= Squad.EARSHOT then
				Memory.told(mind.memory, call.who, call.position, call.at)
			end
		end
	end
end

function Squad.call(squad: Squad, mind: any, contact: Memory.Contact, now: number)
	table.insert(squad.calls, { from = mind, who = contact.who, position = contact.position, at = now })
end

-- How far back and to the side everybody walks, in steps of SPACING. Never two
-- in line, so one burst doesn't hit them all.
-- Only two of them walk side by side.
local BESIDE = { 0.2, 0.62 }
local LOOSE = { { 0.8, 0.75 }, { 1.5, -0.55 }, { 2.3, 0.95 }, { 2.9, -0.8 }, { 3.6, 0.35 } }

-- The side this one keeps to when everybody goes to the same place. The first one
-- goes straight there.
function Squad.lane(squad: Squad): Vector3
	local index = #squad.members
	if index == 0 then
		return Vector3.zero
	end
	local angle = index * 2.4 -- never the same side twice
	return Vector3.new(math.cos(angle), 0, math.sin(angle)) * LANE
end

-- Where a follower belongs, or `ahead` studs further on: loosely behind the leader, on
-- the way that one came, so that nobody cuts a corner through a house. Also that
-- way itself, for where there is no room beside it, and which way it goes there.
function Squad.place(squad: Squad, mind: any, ahead: number?): (Vector3?, Vector3, Vector3)
	local _, index = find(squad, mind)
	local leader = squad.members[1]
	if index <= 1 or leader == nil then
		return nil, Vector3.zero, Vector3.zAxis
	end
	local loose = if #squad.members == 2 then BESIDE else LOOSE[(index - 2) % #LOOSE + 1]
	local apart = SPACING * mind.character.apart
	local back = apart * loose[1] - (ahead or 0)
	local trail = leader.trail
	local at, facing, last = leader.position, leader.facing, #trail
	while back > 0 and last > 0 do
		local step = (at - trail[last]) * Vector3.new(1, 0, 1)
		if step.Magnitude >= back then
			at -= step.Unit * back
			back = 0
			break
		end
		back -= step.Magnitude
		at = trail[last]
		last -= 1
	end
	-- The way over a few steps, or every small bend would throw them to the side.
	local before = trail[math.max(last - BENDS, 1)]
	local way = if before then (at - before) * Vector3.new(1, 0, 1) else Vector3.zero
	if way.Magnitude > PRINT then
		facing = way.Unit
	end
	at -= facing * back -- before the first step, or ahead of the leader
	return at + facing:Cross(Vector3.yAxis) * apart * loose[2], at, facing
end

-- The last place on that way where somebody has really been: up to the leader and no
-- further.
function Squad.walked(squad: Squad, mind: any, ahead: number): Vector3?
	local _, on = Squad.place(squad, mind, ahead)
	local leader = squad.members[1]
	if leader == nil then
		return nil
	end
	local beyond = (on - leader.position):Dot(leader.facing) > 0
	return if beyond then leader.position else on
end

-- How many studs further back on that way they are than their place, less than
-- nothing when they are ahead of it.
function Squad.behind(squad: Squad, mind: any): number
	local member, index = find(squad, mind)
	local leader = squad.members[1]
	if member == nil or index <= 1 then
		return 0
	end
	local trail = leader.trail
	local at, gone, nearest, away = leader.position, 0, 0, (leader.position - member.position).Magnitude
	for i = #trail, 1, -1 do
		gone += (at - trail[i]).Magnitude
		at = trail[i]
		local far = (at - member.position).Magnitude
		if far < away then
			nearest, away = gone, far
		end
	end
	local loose = if #squad.members == 2 then BESIDE else LOOSE[(index - 2) % #LOOSE + 1]
	return if away > LOST then away else nearest - SPACING * mind.character.apart * loose[1]
end

-- Which way this one last walked.
function Squad.facing(squad: Squad, mind: any): Vector3?
	local member = find(squad, mind)
	return if member then member.facing else nil
end

-- Which way somebody came to where they stand, over the last few steps. Nil before
-- they have walked anywhere.
function Squad.came(squad: Squad, mind: any): Vector3?
	local member = find(squad, mind)
	local trail: { Vector3 } = if member then member.trail else {}
	if #trail < 2 then
		return nil
	end
	local last, before: Vector3 = trail[#trail], trail[math.max(#trail - BENDS, 1)]
	local way = (last - before) * Vector3.new(1, 0, 1)
	return if way.Magnitude > 1 then way.Unit else nil
end

-- Round the leader instead: the first two ahead of him to both sides, the third
-- behind him.
local RING = { math.rad(50), math.rad(-50), math.rad(180), math.rad(110), math.rad(-110) }

function Squad.round(squad: Squad, mind: any): Vector3?
	local _, index = find(squad, mind)
	local leader = squad.members[1]
	if index <= 1 or leader == nil then
		return nil
	end
	local angle = RING[(index - 2) % #RING + 1]
	return leader.position + CFrame.Angles(0, angle, 0):VectorToWorldSpace(leader.facing) * ROUND
end

-- The one of this kind, if he lives.
function Squad.one(squad: Squad, kind: string): any?
	for _, member in squad.members do
		if member.mind.kind.id == kind then
			return member.mind
		end
	end
	return nil
end

-- Who of the guards is in front of him: the same one until that one is dead or
-- has to look after himself, then whoever is closest.
function Squad.shieldOf(squad: Squad, ward: any): any?
	local now = squad.shield
	if now and now.running == nil and now.broken == nil then
		return now
	end
	local at, best, nearest = Squad.where(squad, ward), nil, math.huge
	for _, member in squad.members do
		local mind = member.mind
		if at and mind.kind.ward == ward.kind.id and mind.running == nil and mind.broken == nil then
			local distance = (member.position - at).Magnitude
			if distance < nearest then
				best, nearest = mind, distance
			end
		end
	end
	squad.shield = best or now
	return squad.shield
end

-- They know of someone, all of them at once.
function Squad.alarm(squad: Squad, now: number)
	if now >= squad.alarmTill then
		squad.alarmAt = now
	end
	squad.alarmTill = now + ALARM
end

function Squad.alarmed(squad: Squad, now: number): boolean
	return now < squad.alarmTill
end

-- One at a time, and only if somebody stays behind to keep them busy.
function Squad.mayFlank(squad: Squad, mind: any, now: number): boolean
	if #squad.members < 2 or now < squad.nextFlank or squad.round then
		return false
	end
	return squad.flanker == nil or squad.flanker == mind
end

function Squad.flank(squad: Squad, mind: any, now: number)
	squad.flanker = mind
	squad.sent = { mind = mind, at = now }
	squad.nextFlank = now + FLANK_AGAIN
end

-- Whether this one waves the friend on who just set off. Only the first who asks.
function Squad.waves(squad: Squad, mind: any, now: number): boolean
	local sent = squad.sent
	if sent == nil or sent.mind == mind then
		return false
	end
	squad.sent = nil
	return now - sent.at < WAVES
end

function Squad.stopFlanking(squad: Squad, mind: any)
	if squad.flanker == mind then
		squad.flanker = nil
	end
end

-- Somebody goes straight at them until then.
function Squad.push(squad: Squad, mind: any, till: number)
	squad.pusher, squad.pushTill = mind, till
end

-- Whether a friend is out there and needs their heads kept down.
function Squad.busy(squad: Squad, mind: any, now: number): boolean
	if squad.flanker ~= nil and squad.flanker ~= mind then
		return true
	elseif squad.pusher ~= nil and squad.pusher ~= mind and now < squad.pushTill then
		return true
	end
	for _, member in squad.members do
		local gives = member.mind.gives
		if member.mind == mind then
			continue
		elseif now < member.mind.needs or gives and not gives.back and now < gives.till then
			return true -- loading, patching itself up, or on the way to the next corner
		end
	end
	return false
end

-- Whether a friend is shooting at them, or just did.
function Squad.covered(squad: Squad, mind: any, now: number): boolean
	for _, member in squad.members do
		if member.mind ~= mind and now - member.mind.firedAt < COVERED then
			return true
		end
	end
	return false
end

-- Whether a friend is putting in a new magazine. Two at once is a bad moment.
function Squad.loading(squad: Squad, mind: any): boolean
	for _, member in squad.members do
		if member.mind ~= mind and member.mind.loads then
			return true
		end
	end
	return false
end

-- Whether a friend is between two places of cover. One at a time.
function Squad.moving(squad: Squad, mind: any): boolean
	for _, member in squad.members do
		local fight = member.mind.fight
		if member.mind ~= mind and fight and fight.spot and fight.phase == "go" then
			return true
		end
	end
	return false
end

-- Somebody died. The others see it, or find them later.
function Squad.lost(squad: Squad, at: Vector3)
	table.insert(squad.dead, at)
	for _, member in squad.members do
		member.mind.fallen = at
	end
end

-- Nobody has to find that one any more.
function Squad.found(squad: Squad, at: Vector3)
	local index = table.find(squad.dead, at)
	if index then
		table.remove(squad.dead, index)
	end
end

-- A friend who searches and has nobody to watch their back.
function Squad.partner(squad: Squad, mind: any, near: Vector3): any?
	for _, member in squad.members do
		local search = member.mind.search
		if member.mind ~= mind and search and search.with == nil and #search.places > 0 then
			local alone = (member.position - near).Magnitude < PAIR
			for _, other in squad.members do
				local own = other.mind.search
				alone = alone and not (own and own.with == member.mind)
			end
			if alone then
				return member.mind
			end
		end
	end
	return nil
end

-- Whether it is this one's turn to run at `goal`. Whoever is furthest back goes
-- next, never the same one twice in a row.
function Squad.runs(squad: Squad, mind: any, goal: Vector3, now: number): boolean
	if squad.runner == nil or now >= squad.runTill then
		local last, best, furthest = squad.runner, nil, -1
		for _, member in squad.members do
			local distance = ((member.position - goal) * Vector3.new(1, 0, 1)).Magnitude
			if member.mind ~= last and distance > furthest then
				best, furthest = member.mind, distance
			end
		end
		squad.runner, squad.runTill = best, now + RUN
	end
	return squad.runner == mind
end

-- It is there, or can't go on. After a breath the next one runs.
function Squad.ran(squad: Squad, mind: any, now: number)
	if squad.runner == mind then
		squad.runTill = math.min(squad.runTill, now + BREATH)
	end
end

-- One grenade at a time.
function Squad.mayThrow(squad: Squad, now: number): boolean
	return now >= squad.nextThrow
end

function Squad.threw(squad: Squad, now: number, blast: Vector3?)
	squad.nextThrow = now + THROW_AGAIN
	squad.blast = if blast then { at = blast, till = now + THROWN } else nil
end

-- Somebody saw a grenade: whoever stands near it knows a moment later.
function Squad.warn(squad: Squad, mind: any, bomb: Vector3, now: number)
	for _, member in squad.members do
		local other = member.mind
		if other ~= mind and other.bomb == nil and (member.position - bomb).Magnitude < WARNS then
			other.bomb = { position = bomb, since = now + 0.15, to = nil, told = true }
		end
	end
end

function Squad.where(squad: Squad, mind: any): Vector3?
	local member = find(squad, mind)
	return if member then member.position else nil
end

-- A friend who stands closer than this, if there is one.
function Squad.beside(squad: Squad, mind: any, at: Vector3, apart: number): Vector3?
	for _, member in squad.members do
		if member.mind ~= mind and (member.position - at).Magnitude < apart then
			return member.position
		end
	end
	return nil
end

-- Whether a friend is between there and where the shots go.
function Squad.ahead(squad: Squad, mind: any, from: Vector3, way: Vector3): boolean
	local level = way * Vector3.new(1, 0, 1)
	if level.Magnitude < 1 then
		return false
	end
	for _, member in squad.members do
		local offset = (member.position - from) * Vector3.new(1, 0, 1)
		local along = offset:Dot(level.Unit)
		if member.mind ~= mind and along > 0 and along < level.Magnitude then
			if (offset - level.Unit * along).Magnitude < 2 + along * 0.04 then
				return true
			end
		end
	end
	return false
end

-- How close the nearest friend is to a place.
function Squad.nearest(squad: Squad, mind: any, place: Vector3): number
	local best = math.huge
	for _, member in squad.members do
		if member.mind ~= mind then
			best = math.min(best, (member.position - place).Magnitude)
		end
	end
	return best
end

-- Cover others are using or running to.
function Squad.taken(squad: Squad, mind: any): { Vector3 }
	local list = {}
	for _, member in squad.members do
		local fight = member.mind.fight
		if member.mind ~= mind then
			local post = fight and fight.post
			table.insert(
				list,
				if fight and fight.spot then fight.spot.position elseif post then post.at else member.position
			)
		end
	end
	return list
end

-- Where friends stand and what they watch while nothing is going on.
function Squad.posts(squad: Squad, mind: any): { any }
	local list = {}
	for _, member in squad.members do
		if member.mind ~= mind and member.mind.post then
			table.insert(list, member.mind.post)
		end
	end
	return list
end

-- Places friends are searching or about to.
function Squad.searched(squad: Squad, mind: any): { Vector3 }
	local list = {}
	for _, member in squad.members do
		local search = member.mind.search
		if member.mind ~= mind and search then
			for _, place in search.places do
				table.insert(list, place)
			end
		end
	end
	return list
end

-- One at a time shoots through a door, for `seconds`, and then nobody for a while.
function Squad.shootsThrough(squad: Squad, mind: any, now: number, seconds: number, pause: number): boolean
	if now >= squad.nextThrough then
		squad.through, squad.nextThrough = mind, now + seconds + pause
		squad.throughTill = now + seconds
	end
	return squad.through == mind and now < squad.throughTill
end

return Squad
