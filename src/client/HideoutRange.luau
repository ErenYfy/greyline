--!strict
-- The shooting range in the hideout: takes one of your own guns after the other
-- in the hands, with rounds that never run out. All of it stays on this screen.
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Effects = require("./Effects")
local GunController = require("./GunController")
local InventoryClient = require("./InventoryClient")
local Items = require(ReplicatedStorage.Shared.Items)
local Lamps = require("./Lamps")
local Practice = require(ReplicatedStorage.Shared.Hideout.Practice)
local RangeTargets = require("./RangeTargets")
local Trying = require("./Trying")
local Vision = require("./Vision")

local HideoutRange = {}

local index = 0 -- which gun is in the hands, 0 for none

local owned: { Items.Item }? = nil -- until something changes

local function guns(): { Items.Item }
	local list = owned or Practice.guns(InventoryClient.person(), InventoryClient.stash())
	owned = list
	return list
end

-- What the key does here, in words.
function HideoutRange.offer(): string
	local list = guns()
	if #list == 0 then
		return "You have no gun that can fire"
	elseif index == 0 then
		return `Try the {Items.name(list[1].id)}`
	elseif #list == 1 then
		return "Put it down"
	end
	return `Next: {Items.name(list[index % #list + 1].id)}`
end

local function hold(list: { Items.Item }, at: number)
	index = at
	RangeTargets.clear()
	GunController.practise(Practice.copy(list[at], function()
		return HttpService:GenerateGUID(false)
	end))
end

function HideoutRange.next()
	local list = guns()
	if #list == 0 or (#list == 1 and index == 1) then
		HideoutRange.putDown()
		return
	end
	hold(list, index % #list + 1)
end

-- Whether this gun has all it needs to fire.
function HideoutRange.ready(uid: string): boolean
	for _, item in guns() do
		if item.uid == uid then
			return true
		end
	end
	return false
end

-- This very gun, from the gunsmith. False when it isn't there or can't fire.
function HideoutRange.take(uid: string): boolean
	local list = guns()
	for i, item in list do
		if item.uid == uid then
			hold(list, i)
			return true
		end
	end
	return false
end

function HideoutRange.putDown()
	if index > 0 then
		index = 0
		GunController.practise(nil)
	end
end

function HideoutRange.holding(): boolean
	return index > 0
end

-- While they stand behind the bench. What they wear works here too.
function HideoutRange.stand(there: boolean)
	if there then
		Trying.start(InventoryClient.person())
	elseif Trying.on() then
		Trying.stop()
	end
end

-- What can be switched on here, for the keys that are shown.
function HideoutRange.has(): { lamps: boolean, light: boolean, tubes: boolean }
	local held, worn = GunController.view(), Trying.has()
	return { lamps = held ~= nil and #held.lamps > 0, light = worn.light, tubes = worn.tubes }
end

-- After the camera is where the eyes are. The kick turns it.
function HideoutRange.frame(dt: number)
	local gun, state = GunController.current()
	if gun and state then
		Practice.refill(gun, state)
	end
	GunController.step(dt) -- also for a hand that goes to the helmet
end

function HideoutRange.start()
	Effects.start()
	GunController.keys()
	RangeTargets.start()
	Lamps.start()
	Vision.start()
	InventoryClient.onChanged(function()
		owned = nil
	end)
end

return HideoutRange
