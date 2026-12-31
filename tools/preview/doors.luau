--!strict
-- Doors in a fight: easing one open a crack, coming in with the boot first, and
-- a locked gate that takes a few kicks. In the station's hall and at a gate in the
-- street; doors.json beside the frames has their leaves.
--
--   lune run tools/preview/doors <gun id> <out folder>
--   THREE=<folder with three> node tools/preview/moves.js <out folder> 960x540 0 weight_scene.js
local First = require("./first")
local harness = require("../../tests/harness")
local roblox = require("@lune/roblox")
local Ease = harness.shared("Core/Ease")
local Heave = harness.shared("View/Heave")
local KickPose = harness.shared("View/KickPose")
local Layout = harness.shared("Map/Doors")
local CFrame, Vector3 = roblox.CFrame, roblox.Vector3

local AHEAD, STILL = Vector3.new(0, 0, -1), Vector3.zero
local film, start = First.film, First.start

type Door = {
	name: string,
	hinge: any,
	wide: number,
	goal: number,
	from: number,
	at: number,
	burst: boolean,
	turn: number,
	slow: number?,
	kickedAt: number,
}

local clock = 0
local door: Door
local chips: { any } = {}

local function numbers(cf: any): { number }
	return { cf:GetComponents() }
end

First.more = function(frame: any)
	clock += 1 / First.FPS
	local since = clock - door.at
	if door.slow then
		door.turn = Ease.approach(door.turn, door.goal, door.slow / First.FPS)
	else
		door.turn = Layout.swing(door.from, door.goal, since, door.burst)
	end
	frame.door = {
		name = door.name,
		at = numbers(Layout.at(door.hinge, door.turn + Layout.shudder(clock - door.kickedAt))),
	}
	frame.chips = {}
	for _, chip in chips do
		local t = clock - chip.at
		if t < chip.life then
			local p = chip.from + chip.way * t - Vector3.new(0, 16 * t * t, 0)
			table.insert(frame.chips, { p.X, p.Y, p.Z, chip.size, t / chip.life, if chip.dust then 1 else 0 })
		end
	end
end

math.randomseed(4)
local function between(low: number, high: number): number
	return low + (high - low) * math.random()
end

local function splinter(strong: number, toward: number)
	for i = 1, math.floor(44 * strong) do
		local dust = i % 3 == 0
		local way = Vector3.new(between(-3, 1), between(-1, 4), toward * between(1, 7))
		table.insert(chips, {
			at = clock,
			from = door.hinge * Vector3.new(door.wide - 0.25, 3.3 + between(-0.3, 0.3), 0.15 * toward),
			way = door.hinge:VectorToWorldSpace(way * (if dust then 0.25 else 1)),
			size = if dust then between(0.5, 1.1) * strong else between(0.06, 0.2),
			life = if dust then 0.7 else 0.55,
			dust = dust,
		})
	end
end

-- `toward` is the side of the hinge they stand on.
local function kick(legs: any, far: number, opens: number?, toward: number, name: string)
	First.far = far
	Heave.kick(legs.mover.heave())
	film(KickPose.LANDS, name)
	splinter(if opens then 1.5 else 0.6, toward)
	if opens then
		door.from, door.goal, door.at, door.burst = door.turn, opens, clock, true
	else
		door.kickedAt = clock
	end
end

local function place(name: string, hinge: any, wide: number, turn: number)
	door = {
		name = name,
		hinge = hinge,
		wide = wide,
		goal = turn,
		from = turn,
		at = clock - 10,
		burst = false,
		turn = turn,
		slow = nil,
		kickedAt = -10,
	}
	chips = {}
end

local HALL = CFrame.new(-10.7, -0.4, -184.92) * CFrame.Angles(0, math.pi / 2, 0)
local function hall()
	place("station_waiting_hall", HALL, 3.92, 0)
	First.base = CFrame.new(-10.7, -0.4, -186.9) * CFrame.Angles(0, math.pi / 2, 0)
end

hall()
local legs = start(0.2, 4.4, 0.2)
film(0.5, "Eased open a crack")
door.slow, door.goal = Layout.SLOW, 17
film(1.1, "Eased open a crack")
legs.held.leanLeft = true
film(1.1, "Eased open a crack")
legs.held.leanLeft = false
film(0.6, "Eased open a crack")

hall()
legs = start(0, 21, 0.2)
legs.controls.way, legs.held.sprint = AHEAD, true
film(0.85, "Kicked open on the run")
while legs.root.Position.Z > 6.2 do
	film(1 / First.FPS, "Kicked open on the run")
end
kick(legs, 3, Layout.WIDE, -1, "Kicked open on the run")
film(0.5, "Kicked open on the run")
legs.controls.way, legs.held.sprint = STILL, false
film(1.5, "Kicked open on the run")

place("link_gate_a", CFrame.new(-14, 0.32, 16.72) * CFrame.Angles(0, math.pi / 2, 0), 4.1, 0)
First.base = CFrame.new(-14, 0.2, 14.66) * CFrame.Angles(0, math.pi / 2, 0)
legs = start(-0.3, 3.7, 0.2)
film(0.5, "Locked: three to five kicks")
for i = 1, 4 do
	kick(legs, 2.9, if i == 4 then Layout.WIDE else nil, -1, "Locked: three to five kicks")
	film(KickPose.TIME - KickPose.LANDS + 0.12, "Locked: three to five kicks")
end
film(1.2, "Locked: three to five kicks")

First.save()
