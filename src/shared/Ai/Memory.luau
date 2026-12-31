--!strict
-- What one enemy knows about others: who it sees, where it last saw them, and
-- noises it hasn't looked into yet. It never knows more than it saw or heard.
export type Contact = {
	who: any,
	level: number, -- 0 nothing, 1 sure
	visible: boolean,
	position: Vector3, -- where it believes they are
	velocity: Vector3,
	seenAt: number,
	flashAt: number?, -- when it last saw their gun flash in the dark
	knownAt: number, -- the latest news of any sort
}

export type Lead = { position: Vector3, at: number, weight: number }

export type Memory = { contacts: { [any]: Contact }, lead: Lead? }

local Memory = {}

Memory.SURE = 1
Memory.HUNCH = 0.35 -- enough to stop and stare
Memory.FORGET = 50 -- seconds without news before it lets someone go
local FADE = 0.22 -- level lost per second while someone is out of sight
local STALE_LEAD = 25

function Memory.new(): Memory
	return { contacts = {}, lead = nil }
end

local function contact(memory: Memory, who: any, position: Vector3): Contact
	local known = memory.contacts[who]
	if known == nil then
		local new: Contact = {
			who = who,
			level = 0,
			visible = false,
			position = position,
			velocity = Vector3.zero,
			seenAt = -math.huge,
			knownAt = -math.huge,
		}
		memory.contacts[who] = new
		return new
	end
	return known
end

-- `rate` is from Senses.notice. True at the moment it becomes sure.
function Memory.see(
	memory: Memory,
	who: any,
	position: Vector3,
	velocity: Vector3,
	rate: number,
	dt: number,
	now: number
): boolean
	local known = contact(memory, who, position)
	local before = known.level
	known.level = math.min(1, known.level + rate * dt)
	known.visible = true
	known.position = position
	known.velocity = velocity
	known.seenAt = now
	known.knownAt = now
	return before < 1 and known.level >= 1
end

-- Call every look for everyone who isn't seen this time.
function Memory.unseen(memory: Memory, who: any, dt: number, now: number)
	local known = memory.contacts[who]
	if known == nil then
		return
	end
	known.visible = false
	if known.level < Memory.SURE then
		known.level -= FADE * dt
		if known.level <= 0 then
			memory.contacts[who] = nil
		end
	elseif now - known.knownAt > Memory.FORGET then
		memory.contacts[who] = nil
	end
end

-- Told by a friend, or worked out from where a bullet came from.
function Memory.told(memory: Memory, who: any, position: Vector3, now: number)
	local known = contact(memory, who, position)
	known.level = 1
	if not known.visible and now > known.knownAt then
		known.position = position
		known.velocity = Vector3.zero
		known.knownAt = now
	end
end

-- A noise. If it comes from someone it's already after, it knows where they went.
function Memory.hear(memory: Memory, who: any?, position: Vector3, weight: number, now: number)
	local known = if who ~= nil then memory.contacts[who] else nil
	if known and known.level >= Memory.SURE then
		Memory.told(memory, who, position, now)
		return
	end
	local lead = memory.lead
	if lead == nil or weight >= lead.weight or now - lead.at > 4 then
		memory.lead = { position = position, at = now, weight = weight }
	end
end

-- The one to worry about: whoever is in sight and close, else the latest news.
function Memory.worst(memory: Memory, from: Vector3): Contact?
	local best: Contact?, bestScore = nil, -math.huge
	for _, known in memory.contacts do
		if known.level < Memory.SURE then
			continue
		end
		local score = known.knownAt - (known.position - from).Magnitude / 40
		if known.visible then
			score += 1000
		end
		if score > bestScore then
			best, bestScore = known, score
		end
	end
	return best
end

function Memory.hunch(memory: Memory): Contact?
	local best: Contact? = nil
	for _, known in memory.contacts do
		if known.level >= Memory.HUNCH and (best == nil or known.level > best.level) then
			best = known
		end
	end
	return best
end

function Memory.freshLead(memory: Memory, now: number): Lead?
	local lead = memory.lead
	if lead and now - lead.at > STALE_LEAD then
		memory.lead = nil
		return nil
	end
	return lead
end

function Memory.forget(memory: Memory, who: any)
	memory.contacts[who] = nil
end

return Memory
