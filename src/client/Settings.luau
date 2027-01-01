--!strict
-- The player's settings on this screen: applies them, and sends changes to be saved.
local ReplicatedFirst = game:GetService("ReplicatedFirst")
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
local zoom, aim, times = 1, 0, 1

local function apply()
	UserInputService.MouseDeltaSensitivity = Rules.look(now, zoom, aim, times)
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

-- Puts these back to how they were in the beginning.
function Settings.reset(ids: { string })
	local new = table.clone(now) :: any
	for _, id in ids do
		new[id] = nil
	end
	take(new)
end

-- The gun in the hands says how far the view is zoomed in, how far it is up and how
-- much closer its sight shows things.
function Settings.look(newZoom: number, newAim: number, newTimes: number?)
	zoom, aim, times = newZoom, newAim, newTimes or 1
	UserInputService.MouseDeltaSensitivity = Rules.look(now, zoom, aim, times)
end

-- How fast a controller's stick turns now, and whether that is while aiming.
function Settings.turn(): (number, boolean)
	return now.stick * Rules.share(now, zoom, aim, times), aim > 0.3
end

function Settings.start()
	apply()
	Net.event("Settings").OnClientEvent:Connect(function(saved: Rules.Settings)
		now, loaded = saved, true
		Speed.begin(now.found)
		apply()
	end)
	-- What a raid runs well at, so the next one starts that way. The hideout is easier.
	Speed.onChange(function(level)
		if loaded and ReplicatedFirst:GetAttribute("Place") == "raid" then
			Settings.change("found", level)
		end
	end)
end

return Settings
