--!strict
-- How far each noise carries for players and for enemies: the numbers of the
-- game, for the script that measures the recordings (hearing.py in the project
-- folder).
--
--     lune run tools/hearing > rows.txt
local harness = require("../tests/harness")
local Hearing, Senses = harness.shared("Hearing"), harness.shared("Ai/Senses")
local Muffling, GunSounds = harness.shared("Muffling"), harness.shared("Guns/Sounds")
local Movement = harness.shared("Movement")
local Sky, WorldSounds = harness.shared("Sky"), harness.shared("WorldSounds")

local HEADSET = 1.35
local WET = { rain = 0.7, wind = 0.4, fog = 0 }

local function row(name: string, path: string, volume: number, range: number, enemies: number?, full: number?)
	local loud, far = Hearing.through(HEADSET, volume, range, 20)
	local reach = enemies or 0
	-- A wall of brick in between.
	local thinner = Muffling.reach(1)
	print(table.concat({
		"row",
		name,
		path,
		tostring(volume),
		tostring(full or 10),
		tostring(range),
		tostring(loud),
		tostring(far),
		tostring(range * thinner),
		string.format("%.0f", reach),
		string.format("%.0f", reach * thinner),
		string.format("%.0f", reach * Sky.hearing(WET :: any)),
	}, ";"))
end
for name, now in
	{
		night = { clock = 1, indoors = false, rain = 0, wind = 0.2 },
		day = { clock = 14, indoors = false, rain = 0, wind = 0.4 },
		rain = { clock = 14, indoors = false, rain = 0.7, wind = 0.4 },
	}
do
	for loop, volume in WorldSounds.ambience(now) do
		print(`bed;{name};{WorldSounds.LOOPS[loop]};{volume}`)
	end
end
local GROUNDS =
	{ "concrete", "wood", "metal", "stairs", "gravel", "glass", "grass", "dirt", "carpet", "mud", "water" }
for _, pace in
	{ { "sprint", Movement.SPRINT }, { "walk", Movement.WALK }, { "crouch", Movement.CROUCH } } :: { { any } }
do
	for _, ground in GROUNDS do
		local low = pace[1] == "crouch"
		local volume, far = WorldSounds.step(pace[2], low, 0, ground)
		row(
			`{pace[1]}, {ground}`,
			`steps/{ground}_{WorldSounds.gait(pace[2])}`,
			volume,
			far,
			Senses.steps(pace[2], low, 0, ground)
		)
	end
end
local L = Senses.LOUDNESS
local volume, far = WorldSounds.landing(44, 0, "concrete")
row("jump down a floor", "steps/concrete_run", volume, far, Senses.landing(44, 0, "concrete"))
-- What the client plays (volume) and the name of its distance in Senses.LOUDNESS.
for _, line in
	{
		{ "door", "doors/wood_open", 0.7, "door" },
		{ "steel door", "doors/metal_open", 0.7, "door" },
		{ "door, eased", "handles/wood_ease", 0.4, "doorEased" },
		{ "door kicked", "impacts/wood", 1.2, "doorKick" },
		{ "door burst", "impacts/splinter", 1.4, "doorBurst" },
		{ "key in a lock", "doors/unlock", 0.6, "key" },
		{ "drawer", "furniture/drawer_open", 0.55, "drawer" },
		{ "searching a bag", "loot/search", 0.4, "search" },
		{ "magazine out", "guns/handling/ar/magOut", 0.5, "reload" },
		{ "bolt forward", "guns/handling/ar/boltRelease", 0.5, "reload" },
		{ "bandage", "loot/cloth", 0.6, "treat" },
		{ "tin opened", "hands/tin_open", 0.6, "treat" },
		{ "grenade pin", "combat/pin", 0.6, "gear" },
		{ "drawing a gun", "gear/draw", 0.4, "gear" },
		{ "lying down", "gear/prone", 0.45, "gear" },
		{ "goggles down", "gear/optic_down", 0.45, "gear" },
		{ "bottle kicked", "loose/bottle", 0.6, "loose" },
		{ "ladder", "steps/ladder", 0.35, "ladder" },
	} :: { { any } }
do
	row(line[1], line[2], line[3], Senses.carries(L[line[4]]), L[line[4]])
end
for _, gun in
	{
		{ "rifle", "ar556", 1 },
		{ "pistol", "pistol9", 1 },
		{ "rifle, suppressed", "ar556", 0.29 },
		{ "pistol, suppressed", "pistol9", 0.3 },
	} :: { { any } }
do
	local set, loud, carries = GunSounds.fired(gun[2], gun[3])
	local quiet = gun[3] < 1
	row(
		gun[1],
		if quiet
			then `guns/{if gun[2] == "ar556" then "quiet_rifle" else "quiet_pistol"}/shot`
			else `guns/{gun[2]}/far`,
		loud,
		carries,
		Senses.shot(carries),
		if set and quiet then 22 else 45
	)
end
