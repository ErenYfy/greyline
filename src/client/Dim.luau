--!strict
-- What lies in total darkness isn't there for the eyes, so nothing on the screen
-- may give it away: whether any light falls on a thing.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GunController = require("./GunController")
local GunLamps = require(ReplicatedStorage.Shared.Guns.Lamps)
local Own = require("./Own")

local Dim = {}

local TOUCH = 3.2 -- studs, this close the hands find it
local DAY = 0.05 -- of the daylight that comes through the windows
local REACHES = 0.75 -- of a lamp's range, further out it's only just there

local function carriesLight(character: Model): boolean
	if
		character:GetAttribute("HeadLight")
		or character:GetAttribute("HoldsLight")
		or character:GetAttribute("NightVisionDown")
	then
		return true
	end
	local mode, held = character:GetAttribute("Lamps"), GunController.view()
	local lamps = if held then held.lamps else GunController.slung()
	if mode and lamps then
		for _, lamp in lamps do
			if lamp.kind == "light" and GunLamps.on(lamp.kind, mode) then
				return true
			end
		end
	end
	return false
end

local function lampOn(position: Vector3, thing: Instance): boolean
	for _, lamp in CollectionService:GetTagged("MapLamp") do
		local light = lamp:FindFirstChildWhichIsA("Light")
		if light and light.Enabled and lamp:IsA("BasePart") then
			local to = lamp.Position - position
			local range = (light :: any).Range * REACHES
			if to.Magnitude < range then
				local hit = workspace:Raycast(position + Vector3.new(0, 0.3, 0), to * 0.9, Own.ray(thing))
				if hit == nil then
					return true
				end
			end
		end
	end
	return false
end

function Dim.shows(thing: BasePart): boolean
	local day = workspace:GetAttribute("Windows")
	if workspace:GetAttribute("Mist") ~= true or (type(day) == "number" and day > DAY) then
		return true
	end
	local character, camera = Players.LocalPlayer.Character, workspace.CurrentCamera
	if character == nil or camera == nil or carriesLight(character) then
		return true
	end
	return (thing.Position - camera.CFrame.Position).Magnitude < TOUCH or lampOn(thing.Position, thing)
end

return Dim
