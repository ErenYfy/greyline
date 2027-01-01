--!strict
-- The same moves with what people carry: lune run tools/preview/weights <gun id> <out folder> <kg>
-- and then moves.js with weight_scene.js, as in weight.luau.
local First = require("./first")
local harness = require("../../tests/harness")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local Stamina = harness.shared("Stamina")
local Vector3 = roblox.Vector3

local AHEAD, STILL = Vector3.new(0, 0, -1), Vector3.zero
local film = First.film
local load = Stamina.load(tonumber(process.args[3]) or 12, 1)

local function start(): any
	local legs = First.start(0, -14, load.share)
	legs.attributes.LoadSpeed = load.speed
	return legs
end

local legs = start()
legs.controls.way = AHEAD
film(2, "Walking")
legs.held.sprint = true
film(2.2, "Running")
legs.controls.way, legs.held.sprint = STILL, false
film(1.4, "Stopping")

legs = start()
film(0.3, "Turning")
for i = 1, 24 do
	legs.yaw = math.rad(70) * (0.5 - 0.5 * math.cos(math.min(1, i / 9) * math.pi))
	film(1 / First.FPS, "Turning")
end
for i = 1, 24 do
	legs.yaw = math.rad(70) * (0.5 + 0.5 * math.cos(math.min(1, i / 9) * math.pi))
	film(1 / First.FPS, "Turning")
end

legs = start()
film(0.3, "Jumping")
legs.jump()
film(1.2, "Jumping")
First.aim(true)
film(1.2, "Bringing up the sights")
First.save()
