--!strict
-- What a new player is told: four cards in the lobby, once, and then one hint
-- at a time in their first raids. Doing what a hint says makes it go away.
local Page = require("./Menu/Page")
local Rules = require("./Raid/Rules")
local Sheet = require("./Menu/Sheet")
local Style = require("./Menu/Style")
local Widgets = require("./Menu/Widgets")

local Intro = {}

type Card = { title: string, lines: { string } }

local CARDS: { Card } = {
	{
		title = "Go in",
		lines = {
			"You take what you're wearing.",
			"Everything in your stash",
			"stays safe at home.",
		},
	},
	{
		title = "Find things",
		lines = {
			"Search crates, shelves and bodies.",
			"Others do the same, and the people",
			"who live here don't want you around.",
		},
	},
	{
		title = "Get out",
		lines = {
			`You have {Rules.LENGTH // 60} minutes to reach a way out.`,
			"[O] shows the time and where they are.",
			"What you carry is yours once you're out.",
		},
	},
	{
		title = "If you die",
		lines = {
			"What you had on you stays there,",
			"except what is in your secure",
			"container. Insurance can help.",
		},
	},
}

-- `by` are the actions (Keys) that show it was understood.
Intro.HINTS = {
	{ text = "W A S D to walk, hold [Shift] to run", by = { "sprint" } },
	{ text = "Turn the mouse wheel to walk slower and quieter, or to zoom a scope while aiming", by = {} },
	{ text = "[C] to crouch, [Z] to lie down. Slow and low is quiet", by = { "crouch", "prone" } },
	{ text = "[Q] and [E] to lean around a corner", by = { "leanLeft", "leanRight" } },
	{ text = "Hold [Right mouse] to aim, and [Shift] with it to hold your breath", by = { "aim" } },
	{
		text = "[X] to see how full the magazine is, held to look into the chamber. [R] to load, twice in a hurry",
		by = { "check", "reload" },
	},
	{ text = "[F] to open doors, search and take things", by = { "interact" } },
	{ text = "[Tab] for your gear", by = { "inventory" } },
	{ text = "[H] to treat your wounds", by = { "heal" } },
	{ text = "[O] shows the time left and the ways out", by = { "raid" } },
	{ text = "[Middle mouse] shows your squad what you look at", by = { "point" } },
	{ text = "[K] to say something. Enemies hear it too", by = { "callout" } },
	{ text = "Jump right in front of a wall to climb over it, or at a run to vault it", by = {} },
	{ text = "Aim over a wall or a window sill and the gun rests on it", by = {} },
	{ text = "[P] for the settings: mouse, volume and keys", by = { "settings" } },
} :: { { text: string, by: { string } } }

local SHOW = 14 -- seconds a hint waits to be tried
local PAUSE = 5 -- between two hints

export type State = { at: number, shown: number, pause: number }

-- `done` hints were had before.
function Intro.new(done: number): State
	return { at = done + 1, shown = 0, pause = PAUSE }
end

-- One frame. Returns the text to show, and true when a hint is over.
function Intro.step(state: State, dt: number, did: { [string]: boolean }): (string?, boolean)
	local hint = Intro.HINTS[state.at]
	if hint == nil then
		return nil, false
	elseif state.pause > 0 then
		state.pause -= dt
		return nil, false
	end
	state.shown += dt
	local over = state.shown >= SHOW
	for _, action in hint.by do
		over = over or did[action] == true
	end
	if over then
		state.at += 1
		state.shown, state.pause = 0, PAUSE
		return nil, true
	end
	return hint.text, false
end

-- The page in the lobby.
function Intro.solve(width: number, height: number): Sheet.Sheet
	local sheet, area = Page.start(width, height)
	local s, px = area.s, area.px
	local gap = px(20)
	local w = (area.w - gap * (#CARDS - 1)) // #CARDS
	local h = px(210)
	local y = Widgets.heading(sheet, area.x, area.y + px(150), area.w, s, "WELCOME TO HALVARD") + px(18)
	for i, card in CARDS do
		local x = area.x + (i - 1) * (w + gap)
		Widgets.panel(sheet, x, y, w, h, s)
		Sheet.text(sheet, x + px(24), y + px(24), w - px(30), card.title, { size = 22 * s, bold = true })
		for line, text in card.lines do
			Sheet.text(sheet, x + px(24), y + px(46 + line * 32), w - px(30), text, {
				size = 16 * s,
				colour = Style.dim,
			})
		end
	end
	Sheet.button(
		sheet,
		(width - px(320)) // 2,
		y + h + px(40),
		px(320),
		px(60),
		"Got it",
		{ name = "back", arg = nil },
		{ size = 20 * s, fill = Style.accent }
	)
	Page.finish(sheet, width, height, { page = "intro" })
	return sheet
end

return Intro
