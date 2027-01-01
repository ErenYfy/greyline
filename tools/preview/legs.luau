--!strict
-- What the player sees while walking, running and climbing, frame by frame, for
-- legs_scene.js. The real client/Mover in a small world of boxes (tests/legs).
--
--   lune run tools/preview/legs <out folder>
--   THREE=<folder with three> node tools/preview/moves.js <out folder> 960x540 0 legs_scene.js
--   ffmpeg -framerate 30 -i <out folder>/%05d.jpg -pix_fmt yuv420p move.mp4
local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")
local Legs = require("../../tests/legs")
local harness = require("../../tests/harness")
local ArmPose = harness.shared("View/ArmPose")
local HandPose = harness.shared("View/HandPose")
local ReachPose = harness.shared("View/ReachPose")
local Vector3 = harness.Vector3

local FPS, FINE = 30, 4 -- the body moves in smaller steps than the film
local AHEAD = Vector3.new(0, 0, -1)
local out = process.args[1]

local boxes = {
	Legs.box(-300, -1, -300, 600, 1, 600),
	Legs.box(-30, 0, -84.7, 60, 3, 0.7), -- run over
	Legs.box(-30, 0, -118.7, 60, 3, 0.7), -- walked over
	Legs.box(-30, 0, -154, 60, 5.3, 10), -- pulled up on
}
local legs = Legs.new(boxes)
local frames: { any } = {}

local function numbers(at: any): { number }
	return { at:GetComponents() }
end

local function reach(): { any }?
	local now = legs.reached[#legs.reached]
	if now == nil then
		return nil
	end
	if now.still and now.still() then
		now.since = math.max(now.since, legs.clock - now.stays)
	end
	local t = legs.clock - now.since
	if t >= ReachPose.TIMES.brace then
		return nil
	end
	local world = legs.camera.CFrame
	local hand = ReachPose.solve("brace", t, ReachPose.AWAY, world:PointToObjectSpace(now.spot)).hand
	local arm = ArmPose.solve(HandPose.LEFT.shoulder, hand, HandPose.LEFT.pole)
	local blocks = {}
	for _, part in { arm.upper, arm.fore } do
		table.insert(blocks, {
			cframe = numbers(world * part.cframe),
			size = { part.size.X, part.size.Y, part.size.Z },
		})
	end
	return blocks
end

local function film(seconds: number, name: string, each: (() -> ())?)
	for _ = 1, seconds * FPS do
		for _ = 1, FINE do
			if each then
				each()
			end
			legs.step(1 / FPS / FINE)
		end
		table.insert(frames, {
			name = name,
			camera = numbers(legs.camera.CFrame),
			blocks = reach() or {},
			speed = legs.speed,
			breath = legs.mover.stamina().legs,
		})
	end
end

local function jumpAt(z: number): () -> ()
	local done = false
	return function()
		if not done and legs.root.Position.Z < z then
			done = true
			legs.jump()
		end
	end
end

legs.pitch = math.rad(-6)
legs.controls.way = AHEAD
for _ = 1, 7 do
	legs.wheel(-1)
end
film(2.5, "slowest walk")
for i = 1, 7 do
	legs.wheel(1)
	film(0.15, "the wheel")
end
film(1.5, "walk")
legs.held.sprint = true
film(1.6, "run")
-- Round a corner and back into line.
local function turn(to: number, time: number)
	local from, t = legs.yaw, 0
	film(time, "sharp turn", function()
		t += 1 / FPS / FINE
		legs.yaw = from + (to - from) * math.min(1, t / time)
	end)
end
turn(math.rad(80), 0.3)
film(0.5, "sharp turn")
turn(math.rad(-80), 0.45)
film(0.55, "sharp turn")
turn(0, 0.3)
film(2.2, "running vault", jumpAt(-81))
legs.held.sprint = false
film(0.6, "walk")
film(3.4, "walking over", jumpAt(-116))
film(5, "pull-up", jumpAt(-142))
local shown = {}
for _, box in boxes do
	local at, size = (box.from + box.to) / 2, box.to - box.from
	table.insert(shown, { at = { at.X, at.Y, at.Z }, size = { size.X, size.Y, size.Z } })
end
fs.writeFile(
	`{out}/frames.json`,
	serde.encode("json", {
		fps = FPS,
		frames = frames,
		boxes = shown,
	})
)
print(#frames, legs.root.Position)
