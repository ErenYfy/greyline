--!strict
-- Which sound belongs to what: the ground under a boot, the wall a bullet
-- hits, the item a hand picks up. The names are files in sounds/world/parts.
local Items = require("./Items")
local Quests = require("./Progress/Quests")
local Senses = require("./Ai/Senses")
local Using = require("./Health/Using")

local WorldSounds = {}

export type Ground =
	"concrete"
	| "wood"
	| "metal"
	| "grass"
	| "dirt"
	| "gravel"
	| "snow"
	| "mud"
	| "water"
	| "carpet"
	| "stairs" -- iron steps and grates, which ring
	| "glass" -- broken, on the floor
	| "rubble"

-- By the name of the Roblox material. Anything else is as hard as concrete.
local GROUND: { [string]: Ground } = {
	Wood = "wood",
	WoodPlanks = "wood",
	Metal = "metal",
	DiamondPlate = "metal",
	CorrodedMetal = "metal",
	Foil = "metal",
	Grass = "grass",
	LeafyGrass = "grass",
	Ground = "dirt",
	Sand = "dirt",
	Sandstone = "dirt",
	Pebble = "gravel",
	Snow = "snow",
	Glacier = "snow",
	Mud = "mud",
	Water = "water",
	Fabric = "carpet",
	Carpet = "carpet",
}

local HIT: { [Ground]: string } = {
	concrete = "concrete",
	wood = "wood",
	metal = "metal",
	grass = "dirt",
	dirt = "dirt",
	gravel = "dirt",
	snow = "dirt",
	mud = "dirt",
	water = "water",
	carpet = "cloth",
	stairs = "metal",
	glass = "concrete",
	rubble = "concrete",
}
local HARD: { [Ground]: boolean } =
	{ concrete = true, metal = true, stairs = true, glass = true, rubble = true }

-- `named` is the attribute Ground on a part: what a see-through block stands for.
function WorldSounds.ground(material: string, named: unknown?): Ground
	if type(named) == "string" and HIT[named :: any] then
		return named :: any
	end
	return GROUND[material] or "concrete"
end

WorldSounds.WET = 0.2 -- so much rain makes the ground wet
local ON_TOP: { [Ground]: { string } } = {
	concrete = { "wet" },
	wood = { "wetwood" },
	metal = { "wetmetal" },
}
local LIKE: { [Ground]: { string } } = {
	stairs = { "metal" },
	glass = { "concrete" },
	rubble = { "gravel", "concrete" },
}

-- The steps to look for on this ground, best first: the later ones stand in
-- for recordings that aren't there. `above` is a floor over the listener.
function WorldSounds.steps(ground: Ground, wet: boolean, above: boolean): { string }
	local names: { string } = {}
	if above then
		table.insert(names, "above")
	end
	if wet then
		table.move(ON_TOP[ground] or {}, 1, 9, #names + 1, names)
	end
	table.insert(names, ground)
	table.move(LIKE[ground] or {}, 1, 9, #names + 1, names)
	return names
end

-- Coming out of the back of it.
local OUT: { [string]: string } = { wood = "splinter", metal = "sheet" }

-- What a bullet sounds like landing in this material, or leaving it. `model` is
-- the name of what it belongs to.
function WorldSounds.impact(material: string, model: string?, out: boolean?): string
	if model and string.find(model, "fence", 1, true) then
		return "impacts/fence"
	end
	local hit = if material == "Glass" then "glass" else HIT[WorldSounds.ground(material)]
	return `impacts/{if out then OUT[hit] or hit else hit}`
end

local FLAT = 0.34 -- hits flatter than about twenty degrees
local OFTEN = 0.7 -- the flattest ones whine away this often

-- Whether a bullet that stopped here is heard whining off. `steep` is 0 along
-- the surface and 1 straight into it, `luck` 0 to 1.
function WorldSounds.glances(material: string, steep: number, luck: number): boolean
	local ground = WorldSounds.ground(material)
	local hard = HARD[ground] or ground == "gravel"
	return hard and material ~= "Glass" and luck < OFTEN * (1 - steep / FLAT)
end

local SOUND = 343 -- metres per second
WorldSounds.PASSES = 90 -- studs a bullet going by can be heard over
local RUSH = 14 -- studs from the head within which a slow one is heard

-- A bullet going by at this many metres per second and studs from the head:
-- the sound and its volume, or nil when nothing is heard.
function WorldSounds.pass(speed: number, away: number): (string?, number)
	if speed > SOUND then
		local near = 1 - away / WorldSounds.PASSES
		return if near > 0 then "passes/crack" else nil, 0.85 * math.max(0, near) ^ 2
	end
	local near = 1 - away / RUSH
	return if near > 0 then "passes/whizz" else nil, 0.6 * math.max(0, near)
end

-- An empty case dropping on it.
function WorldSounds.case(material: string): string
	local ground = WorldSounds.ground(material)
	local hard = HARD[ground] or ground == "wood"
	return if hard then "impacts/case_hard" else "impacts/case_soft"
end

-- An old magazine let fall. `rounds` are still in it.
function WorldSounds.magazine(material: string, rounds: number): string
	local ground = WorldSounds.ground(material)
	local hard = HARD[ground] or ground == "wood"
	return `guns/handling_soft/mag_drop_{if hard then "hard" else "soft"}{if rounds > 0 then "_full" else ""}`
end

-- Studs from one footfall to the next at this speed.
function WorldSounds.stride(speed: number): number
	-- Two steps a second at a walk, nearly three at a run.
	speed = math.max(speed, 1)
	return speed / (0.8 + speed / 9.2)
end

local RUNS = 13 -- studs per second

-- Walking and running are different recordings.
function WorldSounds.gait(speed: number): "walk" | "run"
	return if speed > RUNS then "run" else "walk"
end

local STEP = 0.32 -- volume of a footfall at the usual walk

local LOUD: { [string]: number } = { mud = 0.7 } -- the recording is louder than mud ought to be

-- Volume of a footfall and how far it carries, or nil when it is silent.
-- Enemies hear the same steps, half as far (Senses.LOUDNESS). The recordings are
-- louder on some grounds already, so only the distance follows the ground here.
local function carries(reach: number, ground: Ground?): (number, number)
	local volume = STEP * (reach / Senses.ground(ground) / Senses.LOUDNESS.walk) ^ 0.8
	return volume * (ground and LOUD[ground] or 1), Senses.carries(reach)
end

function WorldSounds.landing(fell: number, load: number?, ground: Ground?): (number, number)
	-- Even the softest one is heard by whoever makes it.
	return carries(Senses.landing(math.max(fell, Senses.LANDS), load, ground) :: number, ground)
end

function WorldSounds.step(speed: number, crouched: boolean, load: number?, ground: Ground?): (number?, number)
	local reach = Senses.steps(speed, crouched, load, ground)
	if reach == nil then
		return nil, 0
	end
	return carries(reach, ground)
end

-- What food and drink come in, by the sound of eating it.
local FOOD: { [string]: string } = { tin = "tin", can = "tin", bottle = "bottle", carton = "bottle" }
local PAPER: { [string]: boolean } = { dispatcher_log = true, burial_ledger = true }

-- What a hand does with an item: pick it up, or put it down.
function WorldSounds.item(id: string): string
	local def = Items.get(id)
	if def == nil then
		return "loot/take"
	elseif def.gun then
		return "loot/gun"
	elseif def.ammo then
		return "loot/ammo"
	elseif def.money then
		return "loot/money"
	elseif def.magazine or def.melee or def.grenade then
		return "loot/metal"
	elseif def.medical then
		return "loot/medical"
	elseif def.food then
		return `loot/{FOOD[Using.get(id).sound] or "wrapper"}`
	elseif def.key then
		return "loot/key"
	elseif def.goods then
		return if PAPER[id] then "loot/paper" elseif def.goods == "tool" then "loot/tool" else "loot/small"
	elseif def.armor then
		return "loot/plate"
	elseif def.grids then
		return "loot/cloth"
	end
	return "loot/take"
end

export type Loop =
	"day"
	| "night"
	| "gusty"
	| "storm"
	| "rain"
	| "roof"
	| "indoors"
	| "drizzle"
	| "gutter"
	| "window"
	| "tin"
WorldSounds.LOOPS = {
	day = "ambience/day",
	night = "ambience/night",
	gusty = "ambience/gusty",
	storm = "weather/wind_strong",
	rain = "weather/rain_out",
	roof = "weather/rain_roof", -- rain as heard from inside
	indoors = "ambience/indoors",
	drizzle = "weather/drizzle", -- light rain, single drops
	gutter = "weather/gutter", -- water running off the roofs
	window = "weather/rain_window", -- against the panes of a room
	tin = "weather/rain_metal", -- on the roof of a hall
} :: { [Loop]: string }

export type Outside = {
	clock: number, -- hour of the day
	indoors: boolean,
	rain: number, -- 0 to 1, like the wind
	wind: number,
	floors: number?, -- between them and the sky, 1 under the roof
	hall: boolean?, -- its roof is sheet metal
}

local HUSH = 0.35 -- of the wind and crickets is left at night, so that steps stand out
local STOREY = 0.4 -- of the rain on the roof is left with each floor in between

-- How loud each loop should be. It gets dark between 19 and 21 and light
-- between 5 and 7; indoors the wind only comes through the walls. Birds and
-- crickets keep quiet in the rain.
function WorldSounds.hush(clock: number): number
	local light = math.clamp((clock - 5) / 2, 0, 1) * math.clamp((21 - clock) / 2, 0, 1)
	return HUSH + (1 - HUSH) * light
end

function WorldSounds.ambience(now: Outside): { [Loop]: number }
	local light = math.clamp((now.clock - 5) / 2, 0, 1) * math.clamp((21 - now.clock) / 2, 0, 1)
	local outside = if now.indoors then 0.12 else 0.6
	local calm = outside * (1 - 0.7 * now.rain)
	local storm = math.clamp((now.wind - 0.5) / 0.5, 0, 1)
	local hush = WorldSounds.hush(now.clock)
	local roof = if now.indoors then 0.6 * now.rain * STOREY ^ math.max(0, (now.floors or 1) - 1) else 0
	return {
		day = calm * light,
		night = calm * (1 - light) * hush,
		gusty = outside * 0.8 * now.wind * (1 - storm) * hush,
		storm = outside * 0.9 * storm,
		rain = if now.indoors then 0 else 0.7 * now.rain,
		roof = if now.hall then 0 else roof,
		tin = if now.hall then roof else 0,
		window = if now.indoors and not now.hall then 0.35 * now.rain else 0,
		indoors = if now.indoors then 0.5 else 0,
		drizzle = outside
			* 0.7
			* math.clamp(now.rain * 4, 0, 1)
			* math.clamp(1.5 - 1.5 * now.rain, 0, 1)
			* hush,
		gutter = outside * 0.4 * math.clamp((now.rain - 0.3) / 0.4, 0, 1),
	}
end

-- The war beyond the map: guns too big for anyone in the raid, a helicopter,
-- a siren in the next town. Never gunfire, which would send people looking.
WorldSounds.WAR = { "far/boom", "far/boom", "far/boom", "far/truck", "far/heli", "far/siren" }

-- One of them and its volume. `roll` is 0 to 1.
function WorldSounds.war(roll: number, indoors: boolean): (string, number)
	local name = WorldSounds.WAR[math.min(#WorldSounds.WAR, math.floor(roll * #WorldSounds.WAR) + 1)]
	return name, if indoors then 0.12 else 0.35
end

-- Seconds until the next one.
function WorldSounds.warPause(roll: number): number
	return 70 + 140 * roll
end

local NEAR_THUNDER = 3 -- seconds after the flash

-- Thunder that comes this many seconds after its flash, and its volume.
function WorldSounds.thunder(delay: number, indoors: boolean): (string, number)
	local volume = math.clamp(1.1 - delay * 0.06, 0.25, 1) * (if indoors then 0.55 else 1)
	return if delay < NEAR_THUNDER then "weather/thunder_near" else "weather/thunder_far", volume
end

-- A door by its material ("wood", "metal", "glass") as it opens or closes.
function WorldSounds.door(material: string, open: boolean): string
	local known = if material == "metal" or material == "glass" then material else "wood"
	return `doors/{known}_{if open then "open" else "close"}`
end

-- by uid; `fitted` when it is worn or built onto something, not lying in a grid
export type Held = { [string]: { id: string, place: string, count: number, holder: string, fitted: boolean } }

-- Everything in these, and where, to see what a move changed.
function WorldSounds.held(...: Items.Item): Held
	local held: Held = {}
	local function look(item: Items.Item, holder: string, place: string, fitted: boolean)
		held[item.uid] = {
			id = item.id,
			place = place,
			count = item.count or 1,
			holder = holder,
			fitted = fitted,
		}
		for slot, worn in item.parts or {} do
			look(worn, item.uid, `{item.uid} {slot}`, true)
		end
		for g, grid in item.grids or {} do
			for _, placed in grid do
				look(placed.item, item.uid, `{item.uid} {g} {placed.x} {placed.y}`, false)
			end
		end
	end
	for _, root in { ... } do
		look(root, "", "", false)
	end
	return held
end

-- The sound of something new, or nil when nothing was picked up. A new gun
-- sounds like a gun, not like the parts on it.
function WorldSounds.gained(before: Held, after: Held): string?
	for uid, now in after do
		local was = before[uid]
		local withHolder = after[now.holder] ~= nil and before[now.holder] == nil
		if (was == nil and not withHolder) or (was and now.count > was.count) then
			return WorldSounds.item(now.id)
		end
	end
	return nil
end

-- The sound of what changed, or nil when nothing moved.
function WorldSounds.change(before: Held, after: Held): string?
	local new = WorldSounds.gained(before, after)
	if new then
		return new
	end
	local moved: string? = nil
	local loosened = false
	for uid, now in after do
		local was = before[uid]
		if was.place ~= now.place then
			moved = now.id
			local def = Items.get(now.id)
			if def and def.part and now.fitted then
				return "gunsmith/fit"
			elseif def and def.part and was.fitted then
				loosened = true
			end
		end
	end
	if loosened then
		return "gunsmith/off"
	end
	for uid in before do
		if after[uid] == nil then
			return "loot/put"
		end
	end
	if moved then
		local sound = WorldSounds.item(moved)
		return if sound == "loot/take" then "loot/put" else sound
	end
	return nil
end

local function marks(held: Held): number
	local sum = 0
	for _, now in held do
		local def = Items.get(now.id)
		sum += if def and def.money then now.count else 0
	end
	return sum
end

-- In the lobby: buying and selling sound like money, the rest like `change`.
function WorldSounds.deal(before: Held, after: Held): string?
	return if marks(before) ~= marks(after) then "loot/money" else WorldSounds.change(before, after)
end

-- What it sounds like when a way out got what it asked for (Extracts.Status).
function WorldSounds.exit(asked: string?): string?
	return if asked == "key"
		then "raid/unlock"
		elseif asked == "pay" then "raid/pay"
		elseif asked == "call" then "raid/radio"
		else nil
end

-- What a click in a menu does, by the name of its action.
local CLICKS: { [string]: string } = {
	back = "menu/back",
	close = "menu/back",
	leave = "menu/back",
	stop = "menu/back",
	decline = "menu/back",
	closeItem = "menu/back",
	splitNo = "menu/back",
	tab = "menu/tab",
	playerTab = "menu/tab",
	go = "menu/tab",
	mode = "menu/tab",
	group = "menu/tab",
	room = "menu/tab",
	who = "menu/tab",
	builds = "menu/tab",
	sort = "menu/tab",
	trader = "menu/tab",
	filter = "menu/tab",
	page = "menu/tab",
	sellPage = "menu/tab",
	only = "menu/tab",
	late = "menu/tab",
	next = "menu/tab",
	start = "menu/raid",
	["return"] = "menu/raid",
	ready = "menu/confirm",
	splitYes = "menu/confirm",
	accept = "menu/confirm",
	insure = "menu/confirm",
	repair = "work/repair",
}

function WorldSounds.click(action: string): string
	return CLICKS[action] or "menu/click"
end

-- What changed in someone's levels and quests, or nil when there's nothing to celebrate.
function WorldSounds.progress(before: Quests.Progress, after: Quests.Progress): string?
	if Quests.level(after) > Quests.level(before) then
		return "menu/level"
	end
	local taken = false
	for id, quest in after.quests do
		local was = before.quests[id]
		if quest.done and not (was and was.done) then
			return "menu/quest"
		end
		taken = taken or was == nil
	end
	return if taken then "menu/take" else nil
end

return WorldSounds
