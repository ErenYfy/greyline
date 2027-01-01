--!strict
-- Puts every sound of a move on the moment it belongs to, so a click can't drift
-- from what the hands do when a move is changed. A bolt is heard as it arrives,
-- at the back as well as at the front; a magazine or a cover as it comes loose.
local Cycles = require("./Cycles")

type Share = { at: number, share: number }
type Sound = { at: number, name: string }
-- The parts of a reload that matter here (View/Reloads).
export type Line = {
	sounds: { Sound },
	carry: { number },
	drop: number?,
	tossed: { number }?,
	charge: { Share }?,
	open: { Share }?,
	lift: { Share }?,
	cycle: { number }?,
	bolt: number?,
	eject: number?,
}

local OnTime = {}

local OFF = 0.2 -- of its way: that far along a cover or a cylinder has come loose
local WITHIN = 0.25 -- of the move; a sound further from everything is meant as it is
local FULL = 0.95
local TURNED = 0.3 -- of a bolt that opens in one go is only the handle turning up (GunParts.opened)

-- When something comes loose, when it's all the way back, and when it's home again.
local function ways(list: { Share }?): ({ number }, { number }, { number })
	local loose, back, home = {}, {}, {}
	for i = 2, if list then #list else 0 do
		local before, now = (list :: { Share })[i - 1], (list :: { Share })[i]
		if now.share > before.share then
			if before.share <= 0 then
				table.insert(loose, before.at + OFF * (now.at - before.at))
			end
			if now.share >= FULL then
				table.insert(back, now.at)
			end
		elseif now.share < before.share and now.share <= 0 then
			table.insert(home, now.at)
		end
	end
	return loose, back, home
end

-- The moments each kind of sound can belong to. `turns`: its bolt is opened and
-- shut as one thing, `open`. `pumped`: worked like a pump.
function OnTime.moments(line: Line, turns: boolean?, pumped: boolean?): { [string]: { number } }
	local _, pulled, shut = ways(line.charge)
	local opened, _, closed = ways(line.open)
	local _, up, down = ways(line.lift)
	if turns and line.open then
		for i = 2, #line.open do
			local before, now = line.open[i - 1], line.open[i]
			local span = now.at - before.at
			if now.share > before.share then
				table.insert(up, before.at + TURNED * span)
				table.insert(pulled, now.at)
			elseif now.share < before.share then
				table.insert(shut, now.at - TURNED * span)
				table.insert(down, now.at)
			end
		end
	end
	local cycle = line.cycle
	local action = if cycle then Cycles.get(if pumped then "pump" else "bolt") else nil
	if cycle and action then
		local from, span = cycle[1], cycle[2] - cycle[1]
		for _, sound in action.sounds do
			local into = if sound.name == "chamberBack"
				then pulled
				elseif sound.name == "chamberForward" then shut
				elseif sound.name == "boltUp" then up
				else down
			table.insert(into, from + sound.at * span)
		end
	end
	if line.bolt then
		table.insert(shut, line.bolt)
	end
	local out = { line.drop or line.carry[1] }
	if line.tossed then
		table.insert(out, line.tossed[1])
	end
	return {
		magOut = out,
		magOutLoaded = out,
		magIn = { line.carry[2] },
		chamberBack = pulled,
		chamberForward = shut,
		boltRelease = shut,
		slap = shut,
		boltUp = up,
		boltDown = down,
		open = opened,
		close = closed,
		eject = { line.eject or math.huge },
	}
end

-- The sounds of a move, each where it belongs.
function OnTime.sounds(line: Line, turns: boolean?, pumped: boolean?): { Sound }
	local moments = OnTime.moments(line, turns, pumped)
	local set: { Sound } = {}
	for i, sound in line.sounds do
		local best = sound.at
		local off = WITHIN
		for _, at in moments[sound.name] or {} do
			if math.abs(at - sound.at) < off then
				best, off = at, math.abs(at - sound.at)
			end
		end
		set[i] = { at = best, name = sound.name }
	end
	table.sort(set, function(a: Sound, b: Sound)
		return a.at < b.at
	end)
	return set
end

return OnTime
