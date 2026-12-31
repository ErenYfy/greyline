--!strict
-- Shows everybody what a character is wearing. The server only writes the ids
-- on the character; each player's client puts the models on (Client/Wear).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Carry = require("./Carry")
local HeadLight = require(ReplicatedStorage.Shared.Wear.HeadLight)
local Items = require(ReplicatedStorage.Shared.Items)
local Net = require(ReplicatedStorage.Shared.Net)
local RateLimiter = require(ReplicatedStorage.Shared.Core.RateLimiter)
local Uniforms = require(ReplicatedStorage.Shared.Wear.Uniforms)
local Vision = require(ReplicatedStorage.Shared.Wear.Vision)
local Worn = require(ReplicatedStorage.Shared.Wear.Worn)

local Wear = {}

local CHECK_EVERY = 0.25

local followed: { [Model]: Items.Item } = {}
local limit = RateLimiter.new(4, 4)
local uniforms: { [Model]: string } = {}

local function show(character: Model, item: Items.Item): { string }
	local ids = Worn.list(item)
	table.insert(ids, uniforms[character])
	-- An attribute that is set to what it already was isn't sent again.
	character:SetAttribute("Worn", Worn.write(ids))
	-- Something else in its place starts in the up position.
	if character:GetAttribute("NightVisionDown") and Vision.device(ids) == nil then
		character:SetAttribute("NightVisionDown", nil)
	end
	if character:GetAttribute("VisorDown") and Vision.visor(ids) == nil then
		character:SetAttribute("VisorDown", nil)
	end
	if character:GetAttribute("HeadLight") ~= nil then
		character:SetAttribute("HeadLight", HeadLight.of(ids))
	end
	return ids
end

-- Keeps a character dressed in what `item` has on: a person, or a dead one that
-- is being searched. Call it again with another item to change over.
function Wear.follow(character: Model, item: Items.Item, uniform: string?, look: string?)
	local first = followed[character] == nil
	if first then
		character.Destroying:Once(function()
			followed[character], uniforms[character] = nil, nil
		end)
	end
	followed[character] = item
	uniforms[character] = uniform or uniforms[character] or Uniforms.DEFAULT
	if look then
		character:SetAttribute("Soldier", look) -- who they are, see Wear/Looks
	end
	show(character, item)
	if first and Players:GetPlayerFromCharacter(character) == nil then
		-- Enemies have no hands free for it, so theirs is always down.
		Wear.swing(character, "VisorDown", Vision.visor(Worn.list(item)) ~= nil)
	end
	character:AddTag("Soldier")
end

-- What it wears under everything else.
function Wear.uniform(character: Model): string?
	return uniforms[character]
end

-- Swings night vision or a visor down or up. A visor only stops bullets while it
-- is down.
function Wear.swing(character: Model, what: "NightVisionDown" | "VisorDown", down: boolean)
	character:SetAttribute(what, if down then true else nil)
end

local function onSwing(player: Player, what: unknown)
	local character = player.Character
	local item = character and followed[character]
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if
		character == nil
		or item == nil
		or humanoid == nil
		or humanoid.Health <= 0
		or not limit:allow(player, os.clock())
	then
		return
	end
	local ids = Worn.list(item)
	if what == "nightVision" and Vision.device(ids) then
		Wear.swing(character, "NightVisionDown", not character:GetAttribute("NightVisionDown"))
	elseif what == "visor" and Vision.visor(ids) then
		Wear.swing(character, "VisorDown", not character:GetAttribute("VisorDown"))
	elseif what == "headLight" then
		local on = character:GetAttribute("HeadLight") ~= nil
		character:SetAttribute("HeadLight", if on then nil else HeadLight.of(ids))
	end
end

function Wear.start()
	Net.event("WearSwing").OnServerEvent:Connect(onSwing)
	Players.PlayerRemoving:Connect(function(player)
		limit:forget(player)
	end)
	local waited = 0
	RunService.Heartbeat:Connect(function(dt)
		waited += dt
		if waited < CHECK_EVERY then
			return
		end
		waited = 0
		for character, item in followed do
			-- Not when they are dressed first: the gun isn't in the hands yet then.
			Carry.hang(character, item, show(character, item))
		end
	end)
end

return Wear
