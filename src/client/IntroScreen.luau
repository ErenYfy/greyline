--!strict
-- The introduction (Shared/Intro): a page in the lobby the first time.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Input = require("./Input")
local Intro = require(ReplicatedStorage.Shared.Intro)
local Set = require(ReplicatedStorage.Shared.Menu.Set)
local Sheet = require(ReplicatedStorage.Shared.Menu.Sheet)
local Settings = require("./Settings")

local IntroScreen = {}

function IntroScreen.solve(width: number, height: number): Sheet.Sheet
	return Intro.solve(width, height, Input.show("[O]"))
end

function IntroScreen.soldier(): Set.Shot?
	return Set.INTRO
end

function IntroScreen.click() end

-- Nobody knows yet that a page can be moved, so this one fits every screen.
function IntroScreen.turn() end

-- The lobby opens it by itself until it was read.
function IntroScreen.wanted(): boolean
	return Settings.loaded() and not Settings.get().cards
end

function IntroScreen.close()
	Settings.change("cards", true)
end

return IntroScreen
