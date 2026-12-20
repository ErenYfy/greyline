--!strict
-- Game-wide constants. Pure module.

local Config = {}

Config.GameName = "Greyline"

-- Place IDs are filled in once the experience exists in Creator Hub.
-- 0 means "not published yet": teleports are skipped and logged instead.
Config.PlaceIds = {
	Hideout = 0,
	Raid_Halvard = 0,
}

Config.Raid = {
	DurationSeconds = 35 * 60,
	MinPlayers = 1,
	MaxPlayers = 16,
	MaxSquadSize = 4,
}

Config.Stash = {
	Width = 10,
	BaseHeight = 30,
	HeightPerUpgrade = 10,
	MaxUpgradeLevel = 4,
}

Config.SecureContainer = {
	Width = 2,
	Height = 2,
}

Config.Economy = {
	StartingMarks = 250_000,
}

-- Studio-only test helpers. Ignored on live servers.
Config.Debug = {
	StudioTestWounds = false, -- wound the player shortly after spawning in a Studio play test
	StudioGodMode = true, -- bullets log but do no damage to players in a Studio play test
	StudioSpawnNpcs = true, -- spawn a few AI near the first player in a Studio play test
	StudioOutfit = "op_mtp", -- operator preset the player wears in a Studio play test
	StudioMannequins = true, -- stand every operator preset in a row near spawn in a Studio play test
	-- Primary weapon for the Studio test kit: ar556_sentry, k45_bramble, m12_harrow,
	-- sr308_longrun or b338_ridge. The P9 is always in the holster.
	StudioPrimary = "ar556_sentry",
	-- Side views of the first-person gun and arms with grip markers (F7 toggles).
	ViewmodelBench = false,
	-- Change first-person hold numbers while a play test runs (HoldTune).
	HoldTune = false,
}

-- Bump when the saved profile layout changes; PlayerData migrates older versions.
Config.DataVersion = 2

return table.freeze(Config)
