--!strict
-- What opens over the game in a raid is darker at night, like all there is to read
-- then: eyes that got used to the dark would be blinded.
local Lighting = game:GetService("Lighting")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HudLayout = require(ReplicatedStorage.Shared.Raid.HudLayout)
local Night = require(ReplicatedStorage.Shared.Raid.Night)
local Sheet = require(ReplicatedStorage.Shared.Menu.Sheet)

local Dusk = {}

-- A sheet that was just made: one drawn twice would be dimmed twice.
function Dusk.dim(sheet: Sheet.Sheet): Sheet.Sheet
	if ReplicatedFirst:GetAttribute("Place") == "raid" then
		Sheet.dim(sheet, 1 - HudLayout.NIGHT * Night.depth(Lighting.ClockTime))
	end
	return sheet
end

return Dusk
