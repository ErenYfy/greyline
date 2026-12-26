--!strict
-- The introduction (Shared/Intro): a page in the lobby the first time.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Intro = require(ReplicatedStorage.Shared.Intro)
local Set = require(ReplicatedStorage.Shared.Menu.Set)
local Settings = require("./Settings")

local IntroScreen = {}

IntroScreen.solve = Intro.solve

function IntroScreen.soldier(): Set.Shot?
	return Set.INTRO
end

function IntroScreen.click() end

-- The lobby opens it by itself until it was read.
function IntroScreen.wanted(): boolean
	return Settings.loaded() and not Settings.get().cards
end

function IntroScreen.close()
	Settings.change("cards", true)
end

return IntroScreen
