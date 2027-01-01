--!strict
-- What the weight of the body does to the view and the gun: getting down and
-- up, crawling, starting and stopping, a heavy bag, coming down.
--
--   lune run tools/preview/weight <gun id> <out folder>
--   THREE=<folder with three> node tools/preview/moves.js <out folder> 960x540 0 weight_scene.js
local First = require("./first")
local roblox = require("@lune/roblox")
local CFrame, Vector3 = roblox.CFrame, roblox.Vector3

local AHEAD, STILL = Vector3.new(0, 0, -1), Vector3.zero
local film, start = First.film, First.start

local legs = start(0, -14, 0.2)
film(0.4, "Crouch")
legs.press("crouch")
film(0.9, "Crouch")
legs.press("crouch")
film(1, "Crouch")

film(0.2, "Lie down, crawl, get up")
legs.press("prone")
film(1.6, "Lie down, crawl, get up")
legs.controls.way = AHEAD
film(3.4, "Lie down, crawl, get up")
legs.controls.way = STILL
film(0.4, "Lie down, crawl, get up")
legs.press("prone")
film(1.3, "Lie down, crawl, get up")
legs.press("crouch")
film(0.9, "Lie down, crawl, get up")

legs = start(0, -14, 0.2)
film(0.3, "Sprint and stop")
legs.controls.way, legs.held.sprint = AHEAD, true
film(1.9, "Sprint and stop")
legs.controls.way, legs.held.sprint = STILL, false
film(1.5, "Sprint and stop")

legs = start(0, -14, 1)
film(0.3, "The same with a full bag")
legs.controls.way = AHEAD
film(1.5, "The same with a full bag")
legs.held.sprint = true
film(1.6, "The same with a full bag")
legs.controls.way, legs.held.sprint = STILL, false
film(1.8, "The same with a full bag")

legs = start(0, -20, 0.2)
film(0.3, "Jump, then a drop from the first floor")
legs.jump()
film(1.3, "Jump, then a drop from the first floor")
legs.root.CFrame = CFrame.new(0, 13, -20)
film(1.9, "Jump, then a drop from the first floor")

legs = start(0, -14, 0.2)
film(0.3, "Lean")
legs.held.leanRight = true
film(0.8, "Lean")
legs.held.leanRight, legs.held.leanLeft = false, true
film(0.9, "Lean")
legs.held.leanLeft = false
film(0.8, "Lean")

First.save()
