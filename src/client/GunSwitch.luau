--!strict
-- Changing guns: the one in the hands goes down, the server hands over the
-- other, and that one comes up.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GunController = require("./GunController")
local Input = require("./Input")
local InventoryClient = require("./InventoryClient")
local Items = require(ReplicatedStorage.Shared.Items)

local GunSwitch = {}

local GIVE_UP = 1.5 -- seconds without an answer before the old gun comes back
local SLOTS: { Items.Slot } = { "primary", "secondary", "holster" }

local wanted: string? = nil -- the uid of the gun we asked for
local try = 0

local function done()
	wanted = nil
	GunController.stow("switch", false)
end

local function gunIn(slot: Items.Slot): Items.Item?
	local person = InventoryClient.person()
	local item = person and person.parts and person.parts[slot]
	local def = item and Items.get(item.id)
	return if def and def.gun then item else nil
end

local function switch(slot: Items.Slot)
	local item = gunIn(slot)
	if item == nil or GunController.handsBusy() then
		return
	elseif item.uid == GunController.uid() then
		done() -- changed their mind on the way
		return
	end
	local uid = item.uid
	try += 1
	local this = try
	wanted = uid
	GunController.stow("switch", true, function()
		if wanted == uid and this == try then
			InventoryClient.ask("hold", slot)
		end
	end)
	task.delay(GIVE_UP, function()
		if wanted and this == try then
			done()
		end
	end)
end

-- The next slot that has a gun, for controllers.
local function nextGun()
	local from = 0
	for i, slot in SLOTS do
		local item = gunIn(slot)
		if item and item.uid == (wanted or GunController.uid()) then
			from = i
		end
	end
	for step = 1, #SLOTS - 1 do
		local slot = SLOTS[(from + step - 1) % #SLOTS + 1]
		if gunIn(slot) then
			switch(slot)
			return
		end
	end
end

function GunSwitch.start()
	for _, slot in SLOTS do
		Input.onPressed(slot :: Input.Action, function()
			switch(slot)
		end)
	end
	Input.onPressed("nextGun", nextGun)
	GunController.onHeld(function(uid)
		if wanted and (uid == nil or uid == wanted) then
			done()
		end
	end)
	InventoryClient.onRefused(function(name)
		if name == "hold" and wanted then
			done()
		end
	end)
end

return GunSwitch
