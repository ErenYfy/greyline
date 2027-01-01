--!strict
-- What treating a wound is called on the screen, and why the key for it does nothing.
local Body = require("./Body")
local Items = require("../Items")
local Treat = require("./Treat")
local Zones = require("./Zones")

local Care = {}

local function named(zone: Zones.Zone): string
	return string.lower(Zones.name[zone])
end

-- "Field bandage on your left leg". Food, and pills for the pain, go nowhere.
function Care.words(id: string, plan: Treat.Plan?): string
	local zone = plan and plan.zone
	return if zone then `{Items.name(id)} on your {named(zone)}` else Items.name(id)
end

-- The worst thing nothing can be done about, or that there is nothing to do.
function Care.none(body: Body.Body): string
	local bleeds, destroyed, broken, hurt = false, false, false, false
	for _, part in body.parts do
		if part.heavy then
			return "You have nothing that stops heavy bleeding"
		end
		bleeds = bleeds or part.light
		destroyed = destroyed or part.hp <= 0
		broken = broken or part.broken
		hurt = hurt or part.hp < part.max
	end
	return if bleeds
		then "You have nothing that stops the bleeding"
		elseif destroyed then "You have no surgery kit for a destroyed limb"
		elseif broken then "You have no splint for a broken bone"
		elseif hurt then "You have nothing that heals you"
		else "You aren't hurt"
end

return Care
