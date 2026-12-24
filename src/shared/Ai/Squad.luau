--!strict
-- A few enemies who walk together, warn each other and split up in a fight.
local Memory = require("./Memory")

type Member = { mind: any, position: Vector3, facing: Vector3 }
type Call = { from: any, who: any, position: Vector3, at: number }

export type Squad = {
	members: { Member }, -- the first one leads
	flanker: any?,
	pusher: any?, -- goes straight in
	pushTill: number,
	radio: boolean, -- everyone hears everyone, however far away
	nextFlank: number,
	nextThrow: number,
	calls: { Call },
}

local Squad = {}

Squad.EARSHOT = 95 -- studs a shout carries between friends
local PASS_ON = 0.6 -- seconds before friends know
local FLANK_AGAIN = 14
local THROW_AGAIN = 13
local SPACING = 9

function Squad.new(radio: boolean?): Squad
	return {
		members = {},
		flanker = nil,
		pusher = nil,
		pushTill = 0,
		radio = radio == true,
		nextFlank = 0,
		nextThrow = 0,
		calls = {},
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
	table.insert(squad.members, { mind = mind, position = mind.home, facing = -Vector3.zAxis })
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

-- Where a follower belongs: behind the leader, alternating sides.
function Squad.place(squad: Squad, mind: any): Vector3?
	local _, index = find(squad, mind)
	local leader = squad.members[1]
	if index <= 1 or leader == nil then
		return nil
	end
	local row = math.ceil((index - 1) / 2)
	local side = leader.facing:Cross(Vector3.yAxis) * (if index % 2 == 0 then 1 else -1)
	return leader.position - leader.facing * SPACING * row + side * SPACING * 0.7
end

-- One at a time, and only if somebody stays behind to keep them busy.
function Squad.mayFlank(squad: Squad, mind: any, now: number): boolean
	if #squad.members < 2 or now < squad.nextFlank then
		return false
	end
	return squad.flanker == nil or squad.flanker == mind
end

function Squad.flank(squad: Squad, mind: any, now: number)
	squad.flanker = mind
	squad.nextFlank = now + FLANK_AGAIN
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
	return (squad.flanker ~= nil and squad.flanker ~= mind)
		or (squad.pusher ~= nil and squad.pusher ~= mind and now < squad.pushTill)
end

-- One grenade at a time.
function Squad.mayThrow(squad: Squad, now: number): boolean
	return now >= squad.nextThrow
end

function Squad.threw(squad: Squad, now: number)
	squad.nextThrow = now + THROW_AGAIN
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
			table.insert(list, if fight and fight.spot then fight.spot.position else member.position)
		end
	end
	return list
end

return Squad
