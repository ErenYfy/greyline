--!strict
-- Sound ids by key. Pure module: Audio.luau (client) plays these, the specs
-- check the table. Only Roblox built-in files that ship with every client
-- (rbxasset://sounds/...) are filled in; every "" is a sound that still has to
-- be made and uploaded (Audio skips empty ids silently, so the game runs
-- without them).
--
-- Keys:
--   gun.<weaponId>.<tier>            unsuppressed shot, tier = near | mid | far
--   gun.<weaponId>.supp.<tier>       suppressed shot
--   gun.generic[.supp].<tier>        fallback for weapons without their own set
--   tail.<indoor|outdoor>[.supp]     reverb tail layered on top of the shot
--   crack / whiz                     supersonic crack / subsonic whiz passing by
--   impact.<group> / impact.flesh    bullet impacts by surface
--   step.<group>                     footsteps by floor surface
--   foley.<name>                     weapon handling (mag out/in, bolt, clicks)

export type Tier = "near" | "mid" | "far"

export type Entry = {
	id: string, -- "" = not uploaded yet
	volume: number,
	pitch: number?, -- PlaybackSpeed, default 1
	minDistance: number?, -- RollOffMinDistance, studs
	maxDistance: number?, -- RollOffMaxDistance, studs
	duration: number?, -- stop after this many seconds (for trimming built-in loops)
}

local SoundBank = {}

-- Distance tiers for gunshots, in studs (1 stud = 0.28 m).
SoundBank.TIER_NEAR = 70 -- closer than this: the full "near" report
SoundBank.TIER_MID = 320 -- closer than this: "mid"; anything further is "far"
-- Speed of sound in studs per second (343 m/s), for delaying distant shots.
SoundBank.SPEED_OF_SOUND = 1225

SoundBank.WEAPONS = table.freeze({
	"p9_warden",
	"k45_bramble",
	"ar556_sentry",
	"m12_harrow",
	"sr308_longrun",
	"b338_ridge",
	"p9c_ember",
	"k45p_thorn",
	"r357_lantern",
	"kp18_kestrel",
	"hn57_wisp",
	"t9_hornet",
	"pp9_sable",
	"pdw57_gale",
	"vk74_stray",
	"vk47_bastion",
	"dg556_falke",
	"dw308_talon",
	"vs9_hush",
	"vs12_brute",
	"b20_coach",
	"vd54_steppe",
	"vm91_ploughman",
	"hn308_vantage",
	"lmg556_anvil",
	"vp54_thresher",
	"hn556_lance",
	"hn762_halberd",
	"hn65_pike",
	"dk556_osprey",
	"dg55_harrier",
	"kx556_vigil",
	"kx300_vigil",
	"kr55_tannen",
	"br556_corsair",
	"cb556_bulwark",
	"vk556_marten",
	"vk74k_spur",
	"vku74_cinder",
	"dk762_gyr",
	"vs9m_murmur",
	"vd54b_bittern",
	"dk46_wasp",
	"vp9_ferret",
	"km9_viper",
	"vs21_lynx",
	"cs12_drover",
	"bg9_gallant",
	"dp45_rampart",
})

SoundBank.TIERS = table.freeze({ "near", "mid", "far" } :: { Tier })

-- Surface groups. Roblox material names (Enum.Material.X.Name) map onto these.
SoundBank.GROUPS = table.freeze({
	"concrete",
	"wood",
	"metal",
	"grass",
	"dirt",
	"gravel",
	"sand",
	"snow",
	"water",
	"glass",
	"fabric",
	"plastic",
})

local MATERIAL_GROUP: { [string]: string } = {
	Concrete = "concrete",
	Brick = "concrete",
	Cobblestone = "concrete",
	Granite = "concrete",
	Marble = "concrete",
	Pavement = "concrete",
	Asphalt = "concrete",
	Basalt = "concrete",
	Rock = "concrete",
	Slate = "concrete",
	Limestone = "concrete",
	Sandstone = "concrete",
	CrackedLava = "concrete",
	Salt = "concrete",
	Wood = "wood",
	WoodPlanks = "wood",
	Cardboard = "wood",
	Metal = "metal",
	DiamondPlate = "metal",
	CorrodedMetal = "metal",
	Foil = "metal",
	Grass = "grass",
	LeafyGrass = "grass",
	Ground = "dirt",
	Mud = "dirt",
	Pebble = "gravel",
	Sand = "sand",
	Snow = "snow",
	Ice = "snow",
	Glacier = "snow",
	Water = "water",
	Glass = "glass",
	ForceField = "glass",
	Fabric = "fabric",
	Carpet = "fabric",
	Leather = "fabric",
	Rubber = "fabric",
	Plastic = "plastic",
	SmoothPlastic = "plastic",
	Neon = "plastic",
	Ceramic = "concrete",
	ClayRoofTiles = "concrete",
	RoofShingles = "wood",
	Plaster = "concrete",
}

-- Built-in files (shipped in the client's content/sounds folder; the stock
-- character sounds script uses them).
local STEP_BUILTIN = "rbxasset://sounds/action_footsteps_plastic.mp3"
local WATER_BUILTIN = "rbxasset://sounds/impact_water.mp3"
local LAND_BUILTIN = "rbxasset://sounds/action_jump_land.mp3"

local entries: { [string]: Entry } = {}

local function add(key: string, entry: Entry)
	assert(entries[key] == nil, `duplicate sound key {key}`)
	entries[key] = entry
end

-- Gunshots: every weapon, both variants, all tiers. All need uploads.
local GUN_VOLUME: { [Tier]: number } = { near = 1, mid = 0.8, far = 0.6 }
local GUN_MAX: { [Tier]: number } = { near = 260, mid = 900, far = 2400 }
local function addGunSet(prefix: string)
	for _, tier in SoundBank.TIERS do
		add(
			`{prefix}.{tier}`,
			{ id = "", volume = GUN_VOLUME[tier], minDistance = 12, maxDistance = GUN_MAX[tier] }
		)
		add(
			`{prefix}.supp.{tier}`,
			{ id = "", volume = GUN_VOLUME[tier] * 0.6, minDistance = 6, maxDistance = GUN_MAX[tier] * 0.35 }
		)
	end
end
for _, weaponId in SoundBank.WEAPONS do
	addGunSet(`gun.{weaponId}`)
end
addGunSet("gun.generic")

add("tail.outdoor", { id = "", volume = 0.6, minDistance = 20, maxDistance = 2400 })
add("tail.indoor", { id = "", volume = 0.7, minDistance = 10, maxDistance = 600 })
add("tail.outdoor.supp", { id = "", volume = 0.25, minDistance = 8, maxDistance = 600 })
add("tail.indoor.supp", { id = "", volume = 0.35, minDistance = 6, maxDistance = 200 })

add("crack", { id = "", volume = 0.9, minDistance = 4, maxDistance = 60 })
add("whiz", { id = "", volume = 0.7, minDistance = 4, maxDistance = 40 })

-- Impacts.
for _, group in SoundBank.GROUPS do
	if group == "water" then
		add(
			"impact.water",
			{ id = WATER_BUILTIN, volume = 0.55, pitch = 1.3, minDistance = 4, maxDistance = 120 }
		)
	else
		add(`impact.{group}`, { id = "", volume = 0.7, minDistance = 4, maxDistance = 160 })
	end
end
add("impact.flesh", { id = "", volume = 0.8, minDistance = 4, maxDistance = 120 })

-- Footsteps. Until real step sets are uploaded every hard surface uses the
-- stock footstep file, trimmed to one step, with pitch and volume per group so
-- surfaces still sound different.
local STEP_TUNING: { [string]: { number } } = {
	concrete = { 1.0, 0.55 },
	wood = { 0.85, 0.6 },
	metal = { 1.25, 0.6 },
	grass = { 0.7, 0.3 },
	dirt = { 0.75, 0.35 },
	gravel = { 0.95, 0.5 },
	sand = { 0.65, 0.3 },
	snow = { 0.6, 0.3 },
	glass = { 1.35, 0.5 },
	fabric = { 0.7, 0.25 },
	plastic = { 1.05, 0.5 },
}
for _, group in SoundBank.GROUPS do
	if group == "water" then
		add("step.water", {
			id = WATER_BUILTIN,
			volume = 0.3,
			pitch = 1.6,
			minDistance = 3,
			maxDistance = 70,
			duration = 0.4,
		})
	else
		local tuning = STEP_TUNING[group]
		add(`step.{group}`, {
			id = STEP_BUILTIN,
			volume = tuning[2],
			pitch = tuning[1],
			minDistance = 3,
			maxDistance = 90,
			duration = 0.3,
		})
	end
end
add("step.land", { id = LAND_BUILTIN, volume = 0.6, minDistance = 3, maxDistance = 90 })

-- Weapon handling (played on the local player only, 2D).
for _, name in
	{
		"mag_out",
		"mag_in",
		"bolt_back",
		"bolt_forward",
		"pump",
		"shell_in",
		"dry_fire",
		"malfunction",
		"fix_malfunction",
		"fire_mode",
		"aim_in",
		"aim_out",
		-- Procedural weapon animations (WeaponAnims).
		"charging_handle",
		"slide_release",
		"draw",
		"holster",
		"inspect",
		"mag_check",
		"chamber_check",
		"mag_release",
		"mag_pouch",
		"mag_tap",
		"bolt_catch",
		"lid_open",
		"lid_close",
		-- Melee (MeleeController): the swing's whoosh.
		"melee_swing",
	}
do
	add(`foley.{name}`, { id = "", volume = 0.6 })
end

for _, entry in entries do
	table.freeze(entry)
end
table.freeze(entries)

function SoundBank.get(key: string): Entry?
	return entries[key]
end

function SoundBank.keys(): { string }
	local list: { string } = {}
	for key in entries do
		table.insert(list, key)
	end
	table.sort(list)
	return list
end

-- True when the entry can be played (has an id).
function SoundBank.playable(key: string): boolean
	local entry = entries[key]
	return entry ~= nil and entry.id ~= ""
end

function SoundBank.tier(distance: number): Tier
	if distance < SoundBank.TIER_NEAR then
		return "near"
	elseif distance < SoundBank.TIER_MID then
		return "mid"
	end
	return "far"
end

-- Key for a gunshot, falling back to the generic set when this weapon's file
-- is missing or empty.
function SoundBank.gunshotKey(weaponId: string, suppressed: boolean, tier: Tier): string
	local suffix = if suppressed then `supp.{tier}` else tier
	local own = `gun.{weaponId}.{suffix}`
	if SoundBank.playable(own) then
		return own
	end
	return `gun.generic.{suffix}`
end

function SoundBank.tailKey(indoor: boolean, suppressed: boolean): string
	return `tail.{if indoor then "indoor" else "outdoor"}{if suppressed then ".supp" else ""}`
end

function SoundBank.group(materialName: string): string
	return MATERIAL_GROUP[materialName] or "concrete"
end

function SoundBank.footstepKey(materialName: string): string
	return `step.{SoundBank.group(materialName)}`
end

function SoundBank.impactKey(materialName: string, flesh: boolean): string
	if flesh then
		return "impact.flesh"
	end
	return `impact.{SoundBank.group(materialName)}`
end

return table.freeze(SoundBank)
