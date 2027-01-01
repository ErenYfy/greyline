--!strict
-- On the range there is no character and no server: an empty body stands in for both,
-- so lights, lasers and night vision (client/Lamps, client/Vision) work as in a raid.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HeadLight = require(ReplicatedStorage.Shared.Wear.HeadLight)
local Items = require(ReplicatedStorage.Shared.Items)
local Rules = require(ReplicatedStorage.Shared.Wear.Vision)
local Worn = require(ReplicatedStorage.Shared.Wear.Worn)

local Trying = {}

local body: Model? = nil

-- `person` is what they wear.
function Trying.start(person: Items.Item?)
	local new = body
	if new == nil then
		new = Instance.new("Model")
		new.Name = "Trying"
		Instance.new("Humanoid").Parent = new
		body = new
	end
	local text = if person then Worn.write(Worn.list(person)) else ""
	if (new :: Model):GetAttribute("Worn") ~= text then
		(new :: Model):SetAttribute("Worn", text)
	end
end

function Trying.stop()
	if body then
		body:Destroy()
		body = nil
	end
end

function Trying.on(): boolean
	return body ~= nil
end

-- Whoever looks through these eyes: the character, or the one on the range.
function Trying.body(): Model?
	return body or Players.LocalPlayer.Character
end

-- What they wear that the keys there switch.
function Trying.has(): { light: boolean, tubes: boolean }
	local text = body and body:GetAttribute("Worn")
	local ids = if type(text) == "string" then Worn.read(text) else {}
	return { light = HeadLight.of(ids) ~= nil, tubes = Rules.device(ids) ~= nil }
end

local SWINGS = { nightVision = "NightVisionDown", visor = "VisorDown" }

-- What the server does in a raid (server/Wear). False when it's up to the server.
function Trying.swing(what: string): boolean
	if body == nil then
		return false
	end
	local attribute = SWINGS[what]
	if attribute then
		body:SetAttribute(attribute, if body:GetAttribute(attribute) then nil else true)
	else
		local ids = Worn.read(body:GetAttribute("Worn") :: string)
		body:SetAttribute("HeadLight", if body:GetAttribute("HeadLight") then nil else HeadLight.of(ids))
	end
	return true
end

-- The same for the lamps of the gun (server/GunServer).
function Trying.lamps(mode: string): boolean
	if body == nil then
		return false
	end
	body:SetAttribute("Lamps", if mode ~= "off" then mode else nil)
	return true
end

return Trying
