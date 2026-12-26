--!strict
-- What a new player is told: four cards in the lobby, once. The keys stand on the
-- screen while a raid waits to begin (Raid/HudLayout), never over the game.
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
