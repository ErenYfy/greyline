--!strict
-- What a player can set, and what of it is sensible. Saved with the player.
local Keys = require("./Keys")

export type Settings = {
	mouse: number, -- 1 is as Roblox has it
	aim: number, -- on top of that, while aiming
	all: number, -- loudness, 0 to 1
	world: number,
	menu: number,
	keys: Keys.Custom,
	cards: boolean, -- has read the introduction in the lobby
	hints: number, -- how many hints they have had in raids
}

type Range = { id: string, name: string, from: number, to: number, step: number, usual: number }

local Settings = {}

Settings.MOUSE = {
	{ id = "mouse", name = "Mouse speed", from = 0.1, to = 3, step = 0.1, usual = 1 },
	{ id = "aim", name = "While aiming", from = 0.1, to = 2, step = 0.1, usual = 1 },
} :: { Range }

Settings.VOLUME = {
	{ id = "all", name = "Everything", from = 0, to = 1, step = 0.05, usual = 1 },
	{ id = "world", name = "The world", from = 0, to = 1, step = 0.05, usual = 1 },
	{ id = "menu", name = "Menus", from = 0, to = 1, step = 0.05, usual = 1 },
} :: { Range }

local MOST_HINTS = 100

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
		hints = if type(from.hints) == "number" and from.hints == from.hints
			then math.floor(math.clamp(from.hints, 0, MOST_HINTS))
			else 0,
	}
	for _, list in { Settings.MOUSE, Settings.VOLUME } do
		for _, range in list do
			new[range.id] = fit(range, from[range.id])
		end
	end
	return new
end

-- What the mouse does right now: `zoom` is how much narrower the view is, `aim`
-- how far the gun is up, 0 to 1.
function Settings.look(settings: Settings, zoom: number, aim: number): number
	return settings.mouse * zoom * (1 + (settings.aim - 1) * aim)
end

return Settings
