--!strict
-- Where bodies stood a moment ago. Everybody sees the others late: a runner is
-- drawn where he was a fifth of a second before. So a bullet is flown against the
-- bodies as they stood in the picture its shooter aimed at (server/Rewind).
--
-- The client says where it drew the one it aimed at. That is only ever looked up
-- in what the server saw itself, never further back than MOST, and hardly further
-- than their own connection explains, so a lie is worth very little.
local Rewind = {}

export type Frame = { at: number, root: Vector3, parts: { CFrame } }
export type Track = { frames: { Frame } } -- the oldest first
export type Box = { t: number, normal: Vector3, part: number, place: CFrame }

Rewind.MOST = 0.35 -- seconds
Rewind.FAIR = 0.2 -- and only so far for somebody who is behind something by now
Rewind.SLACK = 0.12 -- on top of what their connection explains, for packets that got lost
Rewind.KEEP = 0.5
Rewind.EVERY = 1 / 30
Rewind.DRAWN = 0.1 -- seconds Roblox draws the others late, on top of the way there and back

local OFF = 2.5 -- studs what they say may be from any place the body was at
local PULL = 2.5 -- studs that a second away from the likely time counts for
local TALL = 5.5 -- studs from the middle of a body to anything of it, lying down too

function Rewind.new(): Track
	return { frames = {} }
end

function Rewind.add(track: Track, frame: Frame)
	local frames = track.frames
	table.insert(frames, frame)
	while frames[1] and frame.at - frames[1].at > Rewind.KEEP do
		table.remove(frames, 1)
	end
end

-- The two frames around a time, and how far it is between them.
local function around(track: Track, at: number): (Frame?, Frame?, number)
	local frames = track.frames
	for i = #frames, 1, -1 do
		local before = frames[i]
		if before.at <= at then
			local after = frames[i + 1] or before
			local long = after.at - before.at
			return before, after, if long > 0 then (at - before.at) / long else 0
		end
	end
	return frames[1], frames[1], 0
end

-- How many seconds ago the body was where they say they saw it. `likely` is what
-- their connection says, which decides when it stood still, and `most` how far back
-- it may be. Nil when it was never there.
function Rewind.back(track: Track, now: number, seen: Vector3, likely: number, most: number): number?
	local frames = track.frames
	local best: number?, least = nil, math.huge
	for i, frame in frames do
		local on = frames[i + 1] or frame
		local move = on.root - frame.root
		local long = move:Dot(move)
		local spots = { 0, 1 }
		if long > 1e-6 then
			spots[3] = math.clamp((seen - frame.root):Dot(move) / long, 0, 1)
		elseif on.at > frame.at then
			spots[3] = math.clamp((now - likely - frame.at) / (on.at - frame.at), 0, 1)
		end
		for _, share in spots do
			local back = now - (frame.at + (on.at - frame.at) * share)
			local off = (frame.root + move * share - seen).Magnitude
			local score = off + math.abs(back - likely) * PULL
			if back <= most and off <= OFF and score < least then
				best, least = math.max(0, back), score
			end
		end
	end
	return best
end

-- Where a line first meets a box, from 0 to 1 of the way, and what faces it there.
function Rewind.box(from: Vector3, move: Vector3, place: CFrame, size: Vector3): (number?, Vector3)
	local at, way = place:PointToObjectSpace(from), place:VectorToObjectSpace(move)
	local enter, leave = -math.huge, math.huge
	local face: Vector3 = Vector3.yAxis
	for _, axis in { Vector3.xAxis, Vector3.yAxis, Vector3.zAxis } do
		local side: Vector3 = axis
		local a, w, half = at:Dot(side), way:Dot(side), size:Dot(side) / 2
		if math.abs(w) < 1e-9 then
			if math.abs(a) > half then
				return nil, face
			end
			continue
		end
		local one, other = (-half - a) / w, (half - a) / w
		if math.min(one, other) > enter then
			enter = math.min(one, other)
			face = side * -math.sign(w)
		end
		leave = math.min(leave, math.max(one, other))
	end
	if enter > leave or enter < 0 or enter > 1 then
		return nil, face
	end
	local normal: Vector3 = place:VectorToWorldSpace(face)
	return enter, normal
end

-- The first part of this body the line meets, as it stood at `at`.
function Rewind.meets(track: Track, at: number, sizes: { Vector3 }, from: Vector3, move: Vector3): Box?
	local before, after, share = around(track, at)
	if before == nil or after == nil then
		return nil
	end
	local root = before.root:Lerp(after.root, share)
	local long = move:Dot(move)
	local near = if long > 0 then math.clamp((root - from):Dot(move) / long, 0, 1) else 0
	if (from + move * near - root).Magnitude > TALL then
		return nil
	end
	local found: Box? = nil
	for i, size in sizes do
		local place = before.parts[i]:Lerp(after.parts[i], share)
		local t, normal = Rewind.box(from, move, place, size)
		if t and (found == nil or t < found.t) then
			found = { t = t, normal = normal, part = i, place = place }
		end
	end
	return found
end

-- The middle of one of its parts at that time.
function Rewind.part(track: Track, at: number, index: number): Vector3?
	local before, after, share = around(track, at)
	return if before and after
		then before.parts[index].Position:Lerp(after.parts[index].Position, share)
		else nil
end

return Rewind
