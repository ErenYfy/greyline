--!strict
-- The keyboard and mouse: what each action is on, what players may change it
-- to, and what a key is called on screen. Keys go by the names Roblox gives them.
local Keys = {}

export type Custom = { [string]: string } -- only what a player changed

type Action = { id: string, name: string, keys: { string } }

-- In the order the settings show them. The first key is the one that can be changed.
Keys.ACTIONS = {
	{ id = "fire", name = "Fire", keys = { "MouseButton1" } },
	{ id = "aim", name = "Aim", keys = { "MouseButton2" } },
	{ id = "reload", name = "Reload", keys = { "R" } },
	{ id = "check", name = "Check the magazine", keys = { "X" } },
	{ id = "mode", name = "Fire mode", keys = { "B" } },
	{ id = "primary", name = "First gun", keys = { "One" } },
	{ id = "secondary", name = "Second gun", keys = { "Two" } },
	{ id = "holster", name = "Pistol", keys = { "Three" } },
	{ id = "melee", name = "Melee", keys = { "V" } },
	{ id = "grenade", name = "Grenade", keys = { "G" } },
	{ id = "nextGrenade", name = "Next grenade", keys = { "T" } },
	{ id = "sprint", name = "Run, hold breath aiming", keys = { "LeftShift" } },
	{ id = "crouch", name = "Crouch", keys = { "C", "LeftControl" } },
	{ id = "prone", name = "Lie down", keys = { "Z" } },
	{ id = "leanLeft", name = "Lean left", keys = { "Q" } },
	{ id = "leanRight", name = "Lean right", keys = { "E" } },
	{ id = "aside", name = "Step aside", keys = { "LeftAlt" } },
	{ id = "interact", name = "Take, open, search", keys = { "F" } },
	{ id = "inventory", name = "Gear", keys = { "Tab" } },
	{ id = "map", name = "Map", keys = { "M" } },
	{ id = "dropPack", name = "Drop the backpack (twice)", keys = { "Comma" } },
	{ id = "heal", name = "Treat wounds", keys = { "H" } },
	{ id = "lamps", name = "Gun lights", keys = { "L" } },
	{ id = "headLight", name = "Helmet light", keys = { "I" } },
	{ id = "nightVision", name = "Night vision", keys = { "N" } },
	{ id = "visor", name = "Visor", keys = { "J" } },
	{ id = "raid", name = "Time and ways out", keys = { "O" } },
	{ id = "point", name = "Point (twice: enemy)", keys = { "MouseButton3" } },
	{ id = "callHelp", name = "Ask the squad for help", keys = { "Y" } },
	{ id = "callCome", name = "Call the squad over", keys = { "U" } },
	{ id = "callout", name = "Say something", keys = { "K" } },
	{ id = "settings", name = "Settings", keys = { "P" } },
} :: { Action }

-- Every key an action can be on. Walking, jumping, the chat and the keys 4 to 9
-- are missing on purpose.
local NAMES: { [string]: string } = {
	MouseButton1 = "Left mouse",
	MouseButton2 = "Right mouse",
	MouseButton3 = "Middle mouse",
	One = "1",
	Two = "2",
	Three = "3",
	LeftShift = "Shift",
	RightShift = "Right Shift",
	LeftControl = "Ctrl",
	RightControl = "Right Ctrl",
	LeftAlt = "Alt",
	RightAlt = "Right Alt",
	CapsLock = "Caps Lock",
	Tab = "Tab",
	Comma = ",",
	Period = ".",
	Semicolon = ";",
	Quote = "'",
	Minus = "-",
	Equals = "=",
	Return = "Enter",
	Up = "Up",
	Down = "Down",
	Left = "Left",
	Right = "Right",
}
for letter in string.gmatch("BCEFGHIJKLMNOPQRTUVXYZ", ".") do
	NAMES[letter] = letter
end

-- Clicking is what menus are for, so what opens one can't be on a click.
local OPENS: { [string]: boolean } = { inventory = true, map = true, settings = true }
local CLICKS: { [string]: boolean } = { MouseButton1 = true, MouseButton2 = true }

local byId: { [string]: Action } = {}
local byLabel: { [string]: string } = {} -- "F" is "interact"
for _, action in Keys.ACTIONS do
	byId[action.id] = action
	byLabel[NAMES[action.keys[1]]] = action.id
end

function Keys.can(key: string, id: string?): boolean
	return NAMES[key] ~= nil and not (id ~= nil and OPENS[id] and CLICKS[key])
end

-- Whether a line may name it, as in "[F]  Open".
function Keys.known(label: string): boolean
	return byLabel[label] ~= nil
end

function Keys.name(key: string): string
	return NAMES[key] or key
end

function Keys.of(custom: Custom, id: string): string
	return custom[id] or byId[id].keys[1]
end

-- Every key of every action. A second key gives way when something else is on it.
function Keys.all(custom: Custom): { [string]: string } -- key: action
	local all: { [string]: string } = {}
	for _, action in Keys.ACTIONS do
		all[Keys.of(custom, action.id)] = action.id
	end
	for _, action in Keys.ACTIONS do
		for i = 2, #action.keys do
			all[action.keys[i]] = all[action.keys[i]] or action.id
		end
	end
	return all
end

-- Puts an action on a key. Whatever was there gets the old key, so nothing is
-- ever without one. Returns the new keys, or nil when the key can't be used.
function Keys.set(custom: Custom, id: string, key: string): Custom?
	if byId[id] == nil or not Keys.can(key, id) then
		return nil
	end
	local new = table.clone(custom)
	local old = Keys.of(custom, id)
	for _, action in Keys.ACTIONS do
		if action.id ~= id and Keys.of(custom, action.id) == key then
			if not Keys.can(old, action.id) then
				return nil
			end
			new[action.id] = old
		end
	end
	new[id] = key
	for _, action in Keys.ACTIONS do
		if new[action.id] == action.keys[1] then
			new[action.id] = nil
		end
	end
	return new
end

-- Only what makes sense, whatever someone sends. Two actions on one key are
-- both put back.
function Keys.clean(raw: unknown): Custom
	local new: Custom = {}
	if type(raw) ~= "table" then
		return new
	end
	for _, action in Keys.ACTIONS do
		local key = (raw :: any)[action.id]
		if type(key) == "string" and Keys.can(key, action.id) and key ~= action.keys[1] then
			new[action.id] = key
		end
	end
	local again = true
	while again do
		again = false
		local on: { [string]: string } = {}
		for _, action in Keys.ACTIONS do
			local key = Keys.of(new, action.id)
			local other = on[key]
			if other then
				new[action.id], new[other], again = nil, nil, true
				break
			end
			on[key] = action.id
		end
	end
	return new
end

-- Lines are written with the usual keys, "[F]  Open". This puts in the player's own,
-- or the button of a controller that the action is on.
function Keys.show(custom: Custom, text: string, buttons: { [string]: string }?): string
	if (next(custom) == nil and buttons == nil) or string.find(text, "[", 1, true) == nil then
		return text
	end
	return (
		string.gsub(text, "%[([^%]]+)%]", function(label: string): string
			local id = byLabel[label]
			local button = if id and buttons then buttons[id] else nil
			return if button then `[{button}]` elseif id then `[{NAMES[Keys.of(custom, id)]}]` else `[{label}]`
		end)
	)
end

return Keys
