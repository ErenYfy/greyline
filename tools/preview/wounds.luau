--!strict
-- What a shot leg and a shot arm do to the one who has them.
--
--   lune run tools/preview/wounds <gun id> <out folder> [before]
--   THREE=<folder with three> node tools/preview/moves.js <out folder> 960x540 0 weight_scene.js
--
-- With "before" the same wounds only make them slower, as they once did.
local First = require("./first")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local Vector3 = roblox.Vector3

local AHEAD, STILL = Vector3.new(0, 0, -1), Vector3.zero
local film, start = First.film, First.start
local now = process.args[3] ~= "before"

local function wound(legs: any, attributes: { [string]: any })
	for name, value in attributes do
		if now or (name ~= "Limp" and name ~= "BadArm") then
			legs.attributes[name] = value
		end
	end
end

local legs = start(0, -14, 0.2)
legs.controls.way = AHEAD
film(1.4, "Walking, both legs fine")
wound(legs, { Limp = 1, HurtSpeed = 0.82, HurtNoSprint = true })
film(5, "A shot breaks the right leg")

legs = start(0, -14, 0.2)
wound(legs, { Limp = 0.5, HurtSpeed = 0.82 })
legs.controls.way, legs.held.sprint = AHEAD, true
film(4, "Running on it with a painkiller")

legs = start(0, -14, 0.2)
wound(legs, { BadArm = -1 })
legs.controls.way = AHEAD
film(2.5, "Left arm broken")
legs.controls.way = STILL
First.aim(true)
film(1.4, "Left arm broken, bringing up the sights")
First.aim(false)
film(0.8, "Left arm broken")

legs = start(0, -14, 0.2)
wound(legs, { BadArm = 1 })
film(1.6, "Right arm broken")
First.aim(true)
film(1.4, "Right arm broken, bringing up the sights")

First.save()
