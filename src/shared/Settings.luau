--!strict
-- What a player can set, and what of it is sensible. Saved with the player.
local Keys = require("./Keys")

export type Settings = {
	mouse: number, -- 1 is as Roblox has it
	stick: number, -- how fast the right stick of a controller turns
	aim: number, -- on top of both, while aiming
	scope: number, -- the same through a scope, and through a strong one
	far: number,
	all: number, -- loudness, 0 to 1
	world: number,
	menu: number,
	fov: number, -- how wide the view is, in degrees
	bob: number, -- how much the head goes with every step, 0 to 1
	hits: number, -- how far a hit throws the view
	fear: number, -- how dark it gets under fire
	aimPress: boolean, -- one press aims and the next one stops
	leanPress: boolean,
	runPress: boolean,
	bodyShown: boolean, -- the small body at the bottom left, also when nothing is wrong
	speedShown: boolean, -- pictures a second
	detail: number, -- how much is drawn, 1 to 3; 0 is as much as the screen can do
	grass: number, -- the same for parts of it; 0 is like the rest
	shadows: number,
	effects: number,
	distance: number,
	softFlash: boolean, -- a stun grenade makes the screen dark instead of white
	found: number, -- what the last raid ran well at, 1 to 3; 0 is not known yet
	keys: Keys.Custom,
	cards: boolean, -- has read the introduction in the lobby
}

export type Range = {
	id: string,
	name: string,
	hint: string?,
	from: number,
	to: number,
	step: number,
	usual: number,
	unit: "%" | "°" | nil,
}
export type Choice = { id: string, name: string, hint: string?, options: { string } } -- counted from 0
export type Switch = { id: string, name: string, hint: string?, off: string, on: string }

local Settings = {}

Settings.MOUSE = {
	{
		id = "mouse",
		name = "Mouse speed",
		hint = "How fast you turn",
		from = 0.1,
		to = 3,
		step = 0.1,
		usual = 1,
	},
	{
		id = "stick",
		name = "Controller speed",
		hint = "How fast the right stick turns you",
		from = 0.1,
		to = 3,
		step = 0.1,
		usual = 1,
	},
	{
		id = "aim",
		name = "While aiming",
		hint = "Iron sights and red dots",
		from = 0.1,
		to = 2,
		step = 0.1,
		usual = 1,
	},
	{
		id = "scope",
		name = "Through a scope",
		hint = "From 2 times closer",
		from = 0.1,
		to = 2,
		step = 0.1,
		usual = 1,
	},
	{
		id = "far",
		name = "Through a strong scope",
		hint = "From 6 times closer",
		from = 0.1,
		to = 2,
		step = 0.1,
		usual = 1,
	},
} :: { Range }

Settings.VOLUME = {
	{
		id = "all",
		name = "Everything",
		hint = "All sounds together",
		from = 0,
		to = 1,
		step = 0.05,
		usual = 1,
		unit = "%",
	},
	{
		id = "world",
		name = "The world",
		hint = "Shots, steps, doors, the wind",
		from = 0,
		to = 1,
		step = 0.05,
		usual = 1,
		unit = "%",
	},
	{
		id = "menu",
		name = "Menus",
		hint = "Clicks, and moving things in your gear",
		from = 0,
		to = 1,
		step = 0.05,
		usual = 1,
		unit = "%",
	},
} :: { Range }

Settings.VIEW = {
	{
		id = "fov",
		name = "Field of view",
		hint = "A wider view makes what is ahead of you smaller",
		from = 60,
		to = 90,
		step = 1,
		usual = 70,
		unit = "°",
	},
	{
		id = "bob",
		name = "Head movement",
		hint = "How much the view moves with every step, and when you limp",
		from = 0,
		to = 1,
		step = 0.05,
		usual = 1,
		unit = "%",
	},
	{
		id = "hits",
		name = "Being hit",
		hint = "How far a hit throws the view. Turned down, the gun takes the knock",
		from = 0.2,
		to = 1,
		step = 0.05,
		usual = 1,
		unit = "%",
	},
	{
		id = "fear",
		name = "Under fire",
		hint = "How dark and blurred it gets when bullets pass close",
		from = 0.3,
		to = 1,
		step = 0.05,
		usual = 1,
		unit = "%",
	},
} :: { Range }

Settings.SWITCHES = {
	{
		id = "aimPress",
		name = "Aim",
		hint = "Press once: until you press it again",
		off = "Hold",
		on = "Press once",
	},
	{
		id = "leanPress",
		name = "Lean",
		hint = "Press once: until you press it again",
		off = "Hold",
		on = "Press once",
	},
	{
		id = "runPress",
		name = "Run",
		hint = "Press once: until you press it again or aim",
		off = "Hold",
		on = "Press once",
	},
	{
		id = "softFlash",
		name = "Stun grenades",
		hint = "Dark is easier on the eyes. You are blind just as long",
		off = "White",
		on = "Dark",
	},
} :: { Switch }

-- What stands on the screen in a raid.
Settings.SCREEN = {
	{
		id = "bodyShown",
		name = "Your body",
		hint = "The small one at the bottom left",
		off = "When it's hurt",
		on = "Always",
	},
} :: { Switch }
Settings.RATE = {
	{
		id = "speedShown",
		name = "Frames a second",
		hint = "How fast the game runs here",
		off = "Hidden",
		on = "Shown",
	},
} :: { Switch }

local SCOPE, STRONG = 1.9, 5.9 -- times closer
local LEVELS = { "Like the rest", "Low", "Medium", "High" }

-- How much is drawn (shared/Speed).
Settings.DRAWN = {
	{
		id = "detail",
		name = "All of it",
		hint = "By itself: less when the game gets slow",
		options = { "By itself", "Low", "Medium", "High" },
	},
	-- No line for the grass: only the old map grows its own. In the town it is the same for everybody.
	{ id = "shadows", name = "Shadows", hint = "Of lamps, people and small things", options = LEVELS },
	{ id = "effects", name = "Effects", hint = "Smoke, sparks, rain, bullet holes", options = LEVELS },
	{
		id = "distance",
		name = "Far away",
		hint = "Trees, lamps, people and small things",
		options = LEVELS,
	},
} :: { Choice }

local function fit(range: Range, value: unknown): number
	if type(value) ~= "number" or value ~= value then
		return range.usual
	end
	-- Counted in steps, so 0.1 + 0.2 stays 0.3.
	local steps = math.round(math.clamp(value, range.from, range.to) / range.step)
	return math.round(steps * range.step * 1000) / 1000
end

-- Only what makes sense, whatever is saved or sent.
function Settings.clean(raw: unknown): Settings
	local from: any = if type(raw) == "table" then raw else {}
	local new: any = {
		keys = Keys.clean(from.keys),
		cards = from.cards == true,
		grass = 0,
		found = if table.find({ 1, 2, 3 }, from.found) then from.found else 0,
	}
	for _, list in { Settings.SWITCHES, Settings.SCREEN, Settings.RATE } do
		for _, switch in list do
			new[switch.id] = from[switch.id] == true
		end
	end
	for _, choice in Settings.DRAWN do
		local value = from[choice.id]
		local fine = type(value) == "number" and value % 1 == 0 and value >= 0 and value < #choice.options
		new[choice.id] = if fine then value else 0
	end
	for _, list in { Settings.MOUSE, Settings.VOLUME, Settings.VIEW } do
		for _, range in list do
			new[range.id] = fit(range, from[range.id])
		end
	end
	return new
end

-- What the mouse does right now: `zoom` is how much narrower the view is, `aim`
-- how far the gun is up, 0 to 1, and `times` how much closer its sight shows things.
function Settings.look(settings: Settings, zoom: number, aim: number, times: number?): number
	return settings.mouse * Settings.share(settings, zoom, aim, times)
end

-- The same without the mouse's own speed.
function Settings.share(settings: Settings, zoom: number, aim: number, times: number?): number
	local power = times or 1
	local own = if power > STRONG then settings.far elseif power > SCOPE then settings.scope else settings.aim
	return zoom * (1 + (own - 1) * aim)
end

return Settings
