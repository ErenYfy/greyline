--!strict
-- Squads in one lobby server. Everybody is always in a squad, alone at first.
-- Players are known by user id, because a squad stays together while its
-- players are away in a raid. Actions return why they didn't work, or nil.
local Rules = require("./Rules")

export type Member = { id: number, ready: boolean, awaySince: number? }
export type Squad = { members: { Member }, raid: string?, late: boolean?, practice: boolean? } -- raid: waiting for this one to leave; late: the time of day they go

export type Book = {
	squads: { Squad },
	invites: { { from: number, to: number, at: number } },
}

local Squads = {}

local KEEP = Rules.LENGTH + 10 * 60 -- seconds a place in the squad is kept
local INVITE = 3 * 60 -- seconds an invite stays; somebody new makes their soldier first

function Squads.new(): Book
	return { squads = {}, invites = {} }
end

function Squads.of(book: Book, id: number): (Squad?, Member?)
	for _, squad in book.squads do
		for _, member in squad.members do
			if member.id == id then
				return squad, member
			end
		end
	end
	return nil, nil
end

-- The first one who is here.
function Squads.leader(squad: Squad): number?
	for _, member in squad.members do
		if member.awaySince == nil then
			return member.id
		end
	end
	return nil
end

local function alone(book: Book, id: number)
	table.insert(book.squads, { members = { { id = id, ready = false } } } :: Squad)
end

local function remove(book: Book, id: number)
	local squad = Squads.of(book, id)
	if squad == nil then
		return
	end
	for i, member in squad.members do
		if member.id == id then
			table.remove(squad.members, i)
			break
		end
	end
	if #squad.members == 0 then
		table.remove(book.squads, table.find(book.squads, squad) :: number)
	end
end

local function forgetInvites(book: Book, gone: (from: number, to: number) -> boolean)
	for i = #book.invites, 1, -1 do
		if gone(book.invites[i].from, book.invites[i].to) then
			table.remove(book.invites, i)
		end
	end
end

-- Someone came in, new or back from a raid.
function Squads.arrive(book: Book, id: number)
	local _, member = Squads.of(book, id)
	if member then
		member.awaySince = nil
		member.ready = false
	else
		alone(book, id)
	end
end

-- Someone left the server. In a raid their place is kept.
function Squads.depart(book: Book, id: number, toRaid: boolean, now: number)
	forgetInvites(book, function(from, to)
		return from == id or to == id
	end)
	local _, member = Squads.of(book, id)
	if member and toRaid then
		member.awaySince = now
		member.ready = false
	else
		remove(book, id)
	end
end

-- Puts somebody who came in back with those they were in a squad with. Those who
-- aren't here keep a place, like after leaving for a raid. `order` is who leads first.
function Squads.gather(book: Book, id: number, mates: { number }, order: { number }, now: number): boolean
	local mine = Squads.of(book, id)
	if mine == nil or #mine.members > 1 or mine.raid or #mates == 0 then
		return false
	end
	local squad = mine
	for _, mate in mates do
		local theirs = Squads.of(book, mate)
		if theirs then
			squad = theirs
			break
		end
	end
	if squad ~= mine then
		if squad.raid or #squad.members >= Rules.SQUAD then
			return false
		end
		remove(book, id)
		table.insert(squad.members, { id = id, ready = false })
	end
	for _, mate in mates do
		if Squads.of(book, mate) == nil and #squad.members < Rules.SQUAD then
			table.insert(squad.members, { id = mate, ready = false, awaySince = now })
		end
	end
	table.sort(squad.members, function(a: Member, b: Member): boolean
		return (table.find(order, a.id) or a.id + #order) < (table.find(order, b.id) or b.id + #order)
	end)
	return true
end

-- Somebody who is away isn't in the squad any more.
function Squads.lose(book: Book, id: number)
	local _, member = Squads.of(book, id)
	if member and member.awaySince then
		remove(book, id)
	end
end

-- Returns the invites that nobody answered.
function Squads.sweep(book: Book, now: number): { { from: number, to: number } }
	local late: { number } = {}
	for _, squad in book.squads do
		for _, member in squad.members do
			if member.awaySince and now - member.awaySince > KEEP then
				table.insert(late, member.id)
			end
		end
	end
	for _, id in late do
		remove(book, id)
	end
	local unanswered: { { from: number, to: number } } = {}
	for i = #book.invites, 1, -1 do
		if now - book.invites[i].at > INVITE then
			table.insert(unanswered, table.remove(book.invites, i) :: any)
		end
	end
	return unanswered
end

function Squads.invite(book: Book, from: number, to: number, now: number): string?
	local squad = Squads.of(book, from)
	local theirs, them = Squads.of(book, to)
	if squad == nil or theirs == nil or them == nil or them.awaySince or from == to then
		return "They aren't here"
	elseif squad.raid then
		return "You're already on your way"
	elseif theirs.raid then
		return "They are about to leave for a raid"
	elseif theirs == squad then
		return "Already in your squad"
	elseif #squad.members >= Rules.SQUAD then
		return "Your squad is full"
	end
	for _, invite in book.invites do
		if invite.from == from and invite.to == to then
			return "Already asked"
		end
	end
	table.insert(book.invites, { from = from, to = to, at = now })
	return nil
end

function Squads.answer(book: Book, id: number, from: number, yes: boolean): string?
	local asked = false
	forgetInvites(book, function(a, b)
		local this = a == from and b == id
		asked = asked or this
		return this
	end)
	if not asked then
		return "That invite is gone"
	elseif not yes then
		return nil
	end
	local squad, mine = Squads.of(book, from), Squads.of(book, id)
	if squad == nil or mine == nil or squad == mine then
		return "That invite is gone"
	elseif squad.raid or mine.raid then
		return "Already on the way to a raid"
	elseif #squad.members >= Rules.SQUAD then
		return "That squad is full"
	end
	remove(book, id)
	table.insert(squad.members, { id = id, ready = false })
	return nil
end

function Squads.leave(book: Book, id: number): string?
	local squad = Squads.of(book, id)
	if squad == nil or #squad.members < 2 then
		return "You're on your own"
	elseif squad.raid then
		return "You're already on your way"
	end
	remove(book, id)
	alone(book, id)
	return nil
end

function Squads.kick(book: Book, id: number, who: number): string?
	local squad = Squads.of(book, id)
	local theirs, them = Squads.of(book, who)
	if squad == nil or squad ~= theirs or them == nil or id == who then
		return "They aren't in your squad"
	elseif Squads.leader(squad) ~= id then
		return "Only the leader can do that"
	elseif squad.raid then
		return "You're already on your way"
	end
	remove(book, who)
	if them.awaySince == nil then
		alone(book, who)
	end
	return nil
end

function Squads.ready(book: Book, id: number, ready: boolean): string?
	local squad, member = Squads.of(book, id)
	if squad == nil or member == nil then
		return "Not here"
	elseif squad.raid then
		return "You're already on your way"
	end
	member.ready = ready
	return nil
end

-- The leader picks the other time of day. Who was ready for a raid by day may have
-- no light with them, so everybody is asked again.
function Squads.plan(book: Book, id: number, late: boolean): string?
	local squad = Squads.of(book, id)
	if squad == nil or Squads.leader(squad) ~= id then
		return "Only the leader can do that"
	elseif squad.raid then
		return "You're already on your way"
	elseif (squad.late == true) ~= late then
		squad.late = late
		for _, member in squad.members do
			member.ready = false
		end
	end
	return nil
end

-- The leader turns a practice raid on or off. Who was ready for the other kind may
-- carry what they wouldn't want to lose, so everybody is asked again.
function Squads.practise(book: Book, id: number, on: boolean): string?
	local squad = Squads.of(book, id)
	if squad == nil or Squads.leader(squad) ~= id then
		return "Only the leader can do that"
	elseif squad.raid then
		return "You're already on your way"
	elseif (squad.practice == true) ~= on then
		squad.practice = on or nil
		for _, member in squad.members do
			member.ready = false
		end
	end
	return nil
end

-- The user ids that go, the leader first, or why they can't.
function Squads.start(book: Book, id: number): ({ number }?, string?)
	local squad = Squads.of(book, id)
	if squad == nil or Squads.leader(squad) ~= id then
		return nil, "Only the leader can start"
	elseif squad.raid then
		return nil, "You're already on your way"
	end
	local ids = { id }
	for _, member in squad.members do
		if member.awaySince then
			return nil, "Someone is still in a raid"
		elseif member.id ~= id then
			if not member.ready then
				return nil, "Not everyone is ready"
			end
			table.insert(ids, member.id)
		end
	end
	return ids, nil
end

return Squads
