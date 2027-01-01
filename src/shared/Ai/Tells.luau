--!strict
-- What they tell each other about you, and you hear it too: nobody in this game
-- has a voice, so it is clicks, knocks on metal and hand signs (shared/Cues).
-- "there" and "contact" come from Fights when somebody is seen. Here a squad says
-- once that it has lost whoever it was after ("lost"), and that it has given up
-- ("clear"), which a second one answers.
local Squad = require("./Squad")
local Thoughts = require("./Thoughts")

type World = Thoughts.World
type Order = Thoughts.Order
type Mind = Thoughts.Mind

-- Of a whole squad, from the first look at somebody until all is quiet again.
export type Tell = {
	seen: number, -- when one of them last saw whoever it is
	lost: boolean, -- has said so
	quiet: number?, -- since when all of them go about their own business
	answer: { from: any, at: number }?,
}

local Tells = {}

Tells.LOST = 5 -- seconds out of everybody's sight
Tells.GONE = 15 -- and this while they still lie in wait
Tells.CLEAR = 2 -- seconds of peace before one of them says so
local ANSWER = 1.2 -- seconds until another one answers
local HEARS = 120 -- studs to who still can

Tells.QUIET = { patrol = true, follow = true, post = true } :: { [string]: boolean }

-- Somebody near enough to hear it.
local function company(m: Mind): boolean
	local at = Squad.where(m.squad, m)
	for _, member in m.squad.members do
		if member.mind ~= m and at and (member.position - at).Magnitude < HEARS then
			return true
		end
	end
	return false
end

-- Looks at what it is about to do and puts in a word where one is due.
function Tells.step(m: Mind, w: World, order: Order)
	local squad = m.squad
	local target = order.target
	local tell = squad.tell :: Tell?
	if target and target.visible and not m.kind.quiet then
		if tell == nil then
			tell = { seen = w.now, lost = false, quiet = nil, answer = nil }
			squad.tell = tell
		elseif order.say == "there" then
			order.say = "contact" -- one has shown them already, or nobody could count the knocks
		end
		local new = tell :: Tell
		new.seen, new.lost, new.quiet, new.answer = w.now, false, nil, nil
		return
	end
	if tell == nil or order.say ~= nil or m.kind.quiet or m.broken then
		return
	end
	local answer = tell.answer
	if answer then
		if answer.from ~= m and w.now >= answer.at then
			squad.tell = nil
			order.say = "clear"
		elseif w.now > answer.at + 3 then
			squad.tell = nil
		end
		return
	end
	if Tells.QUIET[order.state] then
		for _, member in squad.members do
			local other = member.mind.does
			if member.mind ~= m and other and not Tells.QUIET[other] then
				tell.quiet = nil
				return
			end
		end
		local since = tell.quiet or w.now
		tell.quiet = since
		if w.now - since >= Tells.CLEAR then
			local friends = company(m)
			order.say = if friends then "clear" else "clearAlone"
			squad.tell = nil
			if friends then
				tell.answer = { from = m, at = w.now + ANSWER }
				squad.tell = tell
			end
		end
		return
	end
	tell.quiet = nil
	local gone = w.now - tell.seen
	local looks = m.search ~= nil and order.blind ~= true -- off to look, the shooting is over
	if
		not tell.lost
		and gone >= (if looks then Tells.LOST else Tells.GONE)
		and w.now - m.hurtAt >= Tells.LOST
	then
		tell.lost = true
		order.say = if company(m) then "lost" else "lostAlone"
	end
end

return Tells
