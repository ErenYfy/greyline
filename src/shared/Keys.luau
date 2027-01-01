--!strict
-- The keyboard and mouse: what each action is on, what players may change it
-- to, and what a key is called on screen. Keys go by the names Roblox gives them.
local Keys = {}

export type Custom = { [string]: string } -- only what a player changed

-- `group` is the list the settings show it in.
type Action = { id: string, name: string, keys: { string }, group: "gun" | "body" | "squad" }
-- "#W" is how this keyboard calls that key. `pad` is what does it on a controller,
-- with "{ButtonX}" for a button.
type Fixed = { name: string, key: string, pad: string, group: string }

-- In the order the settings show them. The first key is the one that can be changed.
Keys.ACTIONS = {
	{ id = "fire", name = "Fire", keys = { "MouseButton1" }, group = "gun" },
	{ id = "aim", name = "Aim", keys = { "MouseButton2" }, group = "gun" },
	{ id = "reload", name = "Reload", keys = { "R" }, group = "gun" },
	{ id = "check", name = "Magazine (hold: chamber)", keys = { "X" }, group = "gun" },
	{ id = "mode", name = "Fire mode", keys = { "B" }, group = "gun" },
	{ id = "primary", name = "First gun", keys = { "One" }, group = "gun" },
	{ id = "secondary", name = "Second gun", keys = { "Two" }, group = "gun" },
	{ id = "holster", name = "Sidearm", keys = { "Three" }, group = "gun" },
	{ id = "melee", name = "Melee", keys = { "V" }, group = "gun" },
	{ id = "grenade", name = "Grenade", keys = { "G" }, group = "gun" },
	{ id = "nextGrenade", name = "Next grenade", keys = { "T" }, group = "gun" },
	{ id = "sprint", name = "Run, hold breath aiming", keys = { "LeftShift" }, group = "body" },
	{ id = "crouch", name = "Crouch", keys = { "C", "LeftControl" }, group = "body" },
	{ id = "prone", name = "Lie down", keys = { "Z" }, group = "body" },
	{ id = "leanLeft", name = "Lean left", keys = { "Q" }, group = "body" },
	{ id = "leanRight", name = "Lean right", keys = { "E" }, group = "body" },
	{ id = "aside", name = "Step aside", keys = { "LeftAlt" }, group = "body" },
	{ id = "interact", name = "Take, open, search", keys = { "F" }, group = "body" },
	{ id = "inventory", name = "Gear", keys = { "Tab" }, group = "body" },
	{ id = "map", name = "Map", keys = { "M" }, group = "body" },
	{ id = "dropPack", name = "Drop the backpack (twice)", keys = { "Comma" }, group = "body" },
	{ id = "heal", name = "Treat wounds", keys = { "H" }, group = "body" },
	{ id = "lamps", name = "Gun lights and lasers", keys = { "L" }, group = "squad" },
	{ id = "headLight", name = "Helmet light", keys = { "I" }, group = "squad" },
	{ id = "nightVision", name = "Night vision", keys = { "N" }, group = "squad" },
	{ id = "visor", name = "Visor", keys = { "J" }, group = "squad" },
	{ id = "raid", name = "Time and ways out", keys = { "O" }, group = "squad" },
	{ id = "point", name = "Point (twice: enemy)", keys = { "MouseButton3" }, group = "squad" },
	{ id = "callHelp", name = "Ask the squad for help", keys = { "Y" }, group = "squad" },
	{ id = "callCome", name = "Call the squad over", keys = { "U" }, group = "squad" },
	{ id = "callout", name = "Say something", keys = { "K" }, group = "squad" },
	{ id = "settings", name = "Settings", keys = { "P" }, group = "squad" },
} :: { Action }

-- One `under` stands below the one before it.
Keys.GROUPS = {
	{ id = "gun", name = "Guns" },
	{ id = "body", name = "Moving and gear" },
	{ id = "squad", name = "Lights and squad" },
	{ id = "gear", name = "Menus and gear", under = true },
} :: { { id: string, name: string, under: boolean? } }

-- Keys that stay as they are, for whoever looks for them on the settings page.
Keys.FIXED = {
	{ name = "Use a quick item", key = "4 to 9", pad = "Hold {DPadUp}", group = "gun" },
	{
		name = "Zoom of a scope",
		key = "Mouse wheel",
		pad = "{ButtonL2} + {DPadUp}, down",
		group = "gun",
	},
	{ name = "Walk", key = "#W #A #S #D", pad = "Left stick", group = "body" },
	{ name = "Slower or faster", key = "Mouse wheel", pad = "Left stick", group = "body" },
	{ name = "Lean by degrees", key = "Step aside + #A #D", pad = "-", group = "body" },
	{ name = "Jump, climb", key = "Space", pad = "{ButtonA}", group = "body" },
	{ name = "Back in a menu", key = "Backspace", pad = "{ButtonB}", group = "gear" },
	{ name = "Press the bright button", key = "Enter", pad = "{ButtonA} on it", group = "gear" },
	{ name = "Turn what you carry", key = "#R", pad = "{ButtonY}", group = "gear" },
	{ name = "Quick move", key = "Ctrl + click", pad = "{ButtonY}", group = "gear" },
	{ name = "Equip", key = "Alt + click", pad = "{ButtonX}, Equip", group = "gear" },
	{ name = "Split", key = "Shift + click", pad = "{ButtonL1} + {ButtonA}", group = "gear" },
	{ name = "Open or look closer", key = "Wheel click", pad = "{ButtonA} twice", group = "gear" },
	{ name = "Drop", key = "Delete", pad = "{ButtonX}, Drop", group = "gear" },
} :: { Fixed }

-- Every key an action can be on. Missing on purpose: walking, jumping and the keys
-- 4 to 9, Delete (drops things), and what Roblox does something with itself: the
-- chat's slash, the backslash, the arrows (they walk and turn the camera), F9 to F12.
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
	LeftBracket = "[",
	RightBracket = "]",
	Backquote = "`",
	Insert = "Insert",
	Home = "Home",
	End = "End",
	PageUp = "Page Up",
	PageDown = "Page Down",
	KeypadPlus = "Num +",
	KeypadMinus = "Num -",
	KeypadMultiply = "Num *",
	KeypadEnter = "Num Enter",
	KeypadPeriod = "Num .",
}
for i, name in { "Zero", "One", "Two", "Three", "Four", "Five", "Six", "Seven", "Eight", "Nine" } do
	NAMES[`Keypad{name}`] = `Num {i - 1}`
end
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

-- Roblox names a key by where it is on an American keyboard. What is printed on it
-- here can be something else: German keyboards have Z and Y the other way round.
local printed: { [string]: string } = {}
local LARGE =
	{ ["ä"] = "Ä", ["ö"] = "Ö", ["ü"] = "Ü", ["ş"] = "Ş", ["ç"] = "Ç", ["ğ"] = "Ğ", ["ı"] = "I" }

-- `ask` says what this keyboard has on a key, or "" when it doesn't know.
function Keys.read(ask: (key: string) -> string)
	table.clear(printed)
	local list = { "W", "A", "S", "D" }
	for key, name in NAMES do
		-- Only letters and signs. The others have names, and a 1 stays a 1.
		if #name == 1 and not string.find(name, "%d") then
			table.insert(list, key)
		end
	end
	for _, key in list do
		local text = ask(key)
		if (utf8.len(text) or 0) == 1 and string.find(text, "^[%s%c]") == nil then
			-- Turkish keyboards have an i with and one without a dot.
			printed[key] = if text == "i" and key ~= "I" then "İ" else LARGE[text] or string.upper(text)
		end
	end
end

function Keys.name(key: string): string
	return printed[key] or NAMES[key] or key
end

-- "#W #A" with what is printed on those keys.
function Keys.plain(text: string): string
	return (string.gsub(text, "#(%a)", Keys.name))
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

-- What the settings say it is on, the second key with it while that isn't taken.
function Keys.names(custom: Custom, id: string): string
	local text = Keys.name(Keys.of(custom, id))
	local all = Keys.all(custom)
	for i = 2, #byId[id].keys do
		local key = byId[id].keys[i]
		if all[key] == id and key ~= Keys.of(custom, id) then
			text ..= `, {Keys.name(key)}`
		end
	end
	return text
end

-- Puts an action on a key. Whatever was there gets the old key, so nothing is
-- ever without one. Returns the new keys, or nil when the key can't be used, and
-- what had to move.
function Keys.set(custom: Custom, id: string, key: string): (Custom?, string?)
	if byId[id] == nil or not Keys.can(key, id) then
		return nil, nil
	end
	local moved: string? = nil
	local new = table.clone(custom)
	local old = Keys.of(custom, id)
	for _, action in Keys.ACTIONS do
		if action.id ~= id and Keys.of(custom, action.id) == key then
			if not Keys.can(old, action.id) then
				return nil, nil
			end
			new[action.id], moved = old, action.name
		end
	end
	new[id] = key
	for _, action in Keys.ACTIONS do
		if new[action.id] == action.keys[1] then
			new[action.id] = nil
		end
	end
	return new, moved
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
-- or the button of a controller that the action is on. "[#R]" is that very key,
-- whatever the player has on it.
function Keys.show(custom: Custom, text: string, buttons: { [string]: string }?): string
	if string.find(text, "[", 1, true) == nil then
		return text
	end
	return (
		string.gsub(text, "%[([^%]]+)%]", function(label: string): string
			local id = byLabel[label]
			local button = if id and buttons then buttons[id] else nil
			return if button
				then `[{button}]`
				elseif id then `[{Keys.name(Keys.of(custom, id))}]`
				else `[{Keys.plain(label)}]`
		end)
	)
end

return Keys
