--!strict
-- The controller: what each button does, alone, while another one is held, and when
-- it's held itself. The left stick walks, the right one looks, A jumps (Roblox).
local Pad = {}

-- "aim" is while aiming, "over" once the raid is over for this player.
export type When = "LB" | "aim" | "over"
type Bind = { action: string, button: string, when: When?, hold: boolean? }

Pad.HOLD = 0.35 -- seconds until a press counts as held

Pad.BINDS = {
	{ action = "fire", button = "ButtonR2" },
	{ action = "aim", button = "ButtonL2" },
	{ action = "grenade", button = "ButtonR1" },
	{ action = "interact", button = "ButtonY" },
	{ action = "reload", button = "ButtonX" },
	{ action = "check", button = "ButtonX", hold = true },
	{ action = "crouch", button = "ButtonB" },
	{ action = "prone", button = "ButtonB", hold = true },
	{ action = "sprint", button = "ButtonL3" },
	{ action = "melee", button = "ButtonR3" },
	{ action = "heal", button = "DPadUp" },
	{ action = "quickList", button = "DPadUp", hold = true },
	{ action = "mode", button = "DPadLeft" },
	{ action = "point", button = "DPadRight" },
	{ action = "nextGun", button = "DPadDown" },
	{ action = "inventory", button = "ButtonSelect" },
	{ action = "settings", button = "ButtonSelect", hold = true },

	{ action = "zoomIn", button = "DPadUp", when = "aim" },
	{ action = "zoomOut", button = "DPadDown", when = "aim" },
	{ action = "leanLeft", button = "DPadLeft", when = "aim" },
	{ action = "leanRight", button = "DPadRight", when = "aim" },

	{ action = "nextGrenade", button = "ButtonX", when = "LB" },
	{ action = "raid", button = "ButtonY", when = "LB" },
	{ action = "dropPack", button = "ButtonB", when = "LB" },
	{ action = "callout", button = "ButtonR1", when = "LB" },
	{ action = "callHelp", button = "ButtonR3", when = "LB" },
	{ action = "callCome", button = "ButtonL3", when = "LB" },
	{ action = "map", button = "ButtonSelect", when = "LB" },
	{ action = "lamps", button = "DPadUp", when = "LB" },
	{ action = "headLight", button = "DPadRight", when = "LB" },
	{ action = "nightVision", button = "DPadLeft", when = "LB" },
	{ action = "visor", button = "DPadDown", when = "LB" },

	{ action = "interact", button = "ButtonA", when = "over" },
	{ action = "leanLeft", button = "ButtonB", when = "over" }, -- a page back
} :: { Bind }

-- These stay until they are pressed again: a thumb can't hold them and do its work.
Pad.STAYS = { sprint = true, leanLeft = true, leanRight = true } :: { [string]: boolean }

-- What the keyboard does in another way.
Pad.LIKE = { primary = "nextGun", secondary = "nextGun", holster = "nextGun" } :: { [string]: string }

Pad.ORDER = { "over", "LB", "aim" } :: { When }

local XBOX: { [string]: string } = {
	ButtonA = "A",
	ButtonB = "B",
	ButtonX = "X",
	ButtonY = "Y",
	ButtonL1 = "LB",
	ButtonR1 = "RB",
	ButtonL2 = "LT",
	ButtonR2 = "RT",
	ButtonL3 = "LS",
	ButtonR3 = "RS",
	ButtonSelect = "View",
	DPadUp = "Pad up",
	DPadDown = "Pad down",
	DPadLeft = "Pad left",
	DPadRight = "Pad right",
}
local SONY: { [string]: string } = {
	ButtonA = "Cross",
	ButtonB = "Circle",
	ButtonX = "Square",
	ButtonY = "Triangle",
	ButtonL1 = "L1",
	ButtonR1 = "R1",
	ButtonL2 = "L2",
	ButtonR2 = "R2",
	ButtonL3 = "L3",
	ButtonR3 = "R3",
	ButtonSelect = "Touchpad",
}
local names = XBOX

-- Which maker's words are used.
function Pad.sony(on: boolean)
	names = if on then SONY else XBOX
end

function Pad.name(button: string): string
	return names[button] or XBOX[button] or button
end

-- What a button does now: when it's pressed, and when it's held.
function Pad.pick(button: string, now: { [When]: boolean }): (string?, string?)
	for _, when in Pad.ORDER do
		if now[when] then
			for _, bind in Pad.BINDS do
				if bind.button == button and bind.when == when then
					return bind.action, nil
				end
			end
			-- With LB nothing happens by accident.
			if when == "LB" then
				return nil, nil
			end
		end
	end
	local tap: string?, hold: string? = nil, nil
	for _, bind in Pad.BINDS do
		if bind.button == button and bind.when == nil then
			if bind.hold then
				hold = bind.action
			else
				tap = bind.action
			end
		end
	end
	return tap, hold
end

-- "LB + X", "Hold B". Nil when there is no button for it. `over` is for the pages
-- after a raid.
function Pad.label(action: string, over: boolean?): string?
	local found: Bind? = nil
	for _, bind in Pad.BINDS do
		if bind.action == action and (bind.when ~= "over" or over) then
			if found == nil or bind.when == "over" then
				found = bind
			end
		end
	end
	if found == nil then
		return if Pad.LIKE[action] then Pad.label(Pad.LIKE[action]) else nil
	end
	local name = Pad.name(found.button)
	return if found.when == "LB"
		then `{Pad.name("ButtonL1")} + {name}`
		elseif found.when == "aim" then `{Pad.name("ButtonL2")} + {name}`
		elseif found.hold then `Hold {name}`
		else name
end

-- "{ButtonX}" in a line becomes what that button is called.
function Pad.plain(text: string): string
	return (string.gsub(text, "{(%w+)}", Pad.name))
end

local DEAD = 0.14 -- the stick rests here
local TURN, NOD = math.rad(165), math.rad(105) -- a second, all the way
local FASTER, AFTER = 0.7, 0.45 -- held all the way it gets this much faster, in this many seconds

-- How far to look this frame: to the left and up, in radians. `full` is for how long
-- the stick has been all the way, `speed` what the settings and the sight make of it.
function Pad.look(x: number, y: number, full: number, speed: number, dt: number): (number, number)
	local long = math.sqrt(x * x + y * y)
	if long < DEAD then
		return 0, 0
	end
	local push = math.min(1, (long - DEAD) / (1 - DEAD)) ^ 1.8 / long
	local more = 1 + FASTER * math.clamp(full / AFTER, 0, 1)
	return -x * push * TURN * more * speed * dt, y * push * NOD * speed * dt
end

return Pad
