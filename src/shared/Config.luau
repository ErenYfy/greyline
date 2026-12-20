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

-- In-raid HUD options.
Config.Hud = {
	KeyHints = true, -- keybind hint strip along the bottom edge
	-- Show exact round counts. Off: magazines read as rough estimates ("~25"),
	-- as a player would judge them by weight and a mag check.
	ExactAmmo = false,
	-- Size of every HUD block (pips, clock, bars, hints, slots, compass).
	Scale = 1.6,
}

-- Studio-only test helpers. Ignored on live servers.
Config.Debug = {
	StudioTestWounds = false, -- wound the player shortly after spawning in a Studio play test
	StudioGodMode = true, -- bullets log but do no damage to players in a Studio play test
	StudioSpawnNpcs = true, -- spawn a few AI near the first player in a Studio play test
	StudioOutfit = "op_mtp", -- operator preset the player wears in a Studio play test
	StudioMannequins = true, -- stand every operator preset in a row near spawn in a Studio play test
	-- Studio: every mannequin wears this helmet (bare) to check new helmet art; nil = their own kit.
	MannequinHelmet = "helmet_tidewater_tn" :: string?,
	-- Studio: seconds per gun for the hold tour (every primary, then every
	-- handgun, drawn in turn for screenshots); 0 = off.
	HoldTour = 4,
	-- Primary weapon for the Studio test kit: ar556_sentry, k45_bramble, m12_harrow,
	-- sr308_longrun or b338_ridge. The P9 is always in the holster.
	StudioPrimary = "ar556_sentry",
	-- Side views of the first-person gun and arms with grip markers (F7 toggles).
	ViewmodelBench = false,
}

-- Bump when the saved profile layout changes; PlayerData migrates older versions.
Config.DataVersion = 2

return table.freeze(Config)
