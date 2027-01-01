--!strict
-- Everything one sees of shots, hits, blasts, weather and fire. Looks only, and
-- only on this screen; the server decides what really happened. What an effect
-- is made of is data in shared/Effects/Recipes.
local Blood = require("@self/Blood")
local Brass = require("@self/Brass")
local Bullets = require("@self/Bullets")
local Bursts = require("@self/Bursts")
local Fires = require("@self/Fires")
local Lights = require("@self/Lights")
local Marks = require("@self/Marks")
local Nerves = require("@self/Nerves")
local Panes = require("@self/Panes")
local Pool = require("@self/Pool")
local Shots = require("@self/Shots")
local Water = require("@self/Water")
local Wet = require("@self/Wet")

local folder = Instance.new("Folder")
folder.Name = "Effects"
folder.Parent = workspace

local Effects = {
	-- The gun in one's own hands.
	shot = Shots.own,
	barrel = Shots.barrel,
	brass = Brass.throw,
	caught = Brass.caught,
	-- Everybody else's.
	shotBy = Shots.other,
	-- A bullet on its way, own or not.
	bullet = Bullets.fire,
	onLanded = Bullets.onLanded,
	-- Something else that hits a wall or the ground.
	impact = Bullets.impact,
}

function Effects.start()
	Pool.start()
	Marks.start(folder)
	Brass.start(folder)
	Shots.start(folder)
	Bullets.start()
	Bursts.start()
	Blood.start()
	Nerves.start()
	Lights.start()
	Fires.start()
	Water.start()
	Panes.start(folder)
	Wet.start()
end

return Effects
