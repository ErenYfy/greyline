--!strict
-- The player's settings on this screen: applies them, and sends changes to be saved.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Ears = require("./Ears")
local Input = require("./Input")
local MenuSounds = require("./MenuSounds")
local Net = require(ReplicatedStorage.Shared.Net)
local Rules = require(ReplicatedStorage.Shared.Settings)
local Speed = require("./Speed")

local Settings = {}

local WAIT = 0.5 -- seconds after the last change until it is sent

local now: Rules.Settings = Rules.clean(nil)
local loaded = false
local changes = 0
local zoom, aim = 1, 0

local function apply()
	UserInputService.MouseDeltaSensitivity = Rules.look(now, zoom, aim)
	Ears.setVolume(now.all * now.world)
	MenuSounds.setVolume(now.all * now.menu)
	Speed.set(now :: any)
	Input.setKeys(now.keys)
	Input.latch("aim", now.aimPress)
	Input.latch("leanLeft", now.leanPress)
	Input.latch("leanRight", now.leanPress)
	Input.latch("sprint", now.runPress)
end

function Settings.get(): Rules.Settings
	return now
end

-- False until the save has arrived; nothing is saved before that.
function Settings.loaded(): boolean
	return loaded
end

local function take(new: any)
	now = Rules.clean(new)
	apply()
	changes += 1
	local this = changes
	task.delay(WAIT, function()
		if this == changes and loaded then
			Net.event("Settings"):FireServer(now)
		end
	end)
end

function Settings.change(id: string, value: any)
	local new = table.clone(now) :: any
	new[id] = value
	take(new)
end

-- As it was in the beginning, but nobody has to read the introduction again.
function Settings.reset()
	take({ cards = now.cards })
end

-- The gun in the hands says how far the view is zoomed in and how far it is up.
function Settings.look(newZoom: number, newAim: number)
	zoom, aim = newZoom, newAim
	UserInputService.MouseDeltaSensitivity = Rules.look(now, zoom, aim)
end

function Settings.start()
	apply()
	Net.event("Settings").OnClientEvent:Connect(function(saved: Rules.Settings)
		now, loaded = saved, true
		apply()
	end)
end

return Settings
