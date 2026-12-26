--!strict
-- What a new player is told: four cards in the lobby, once. The keys stand on the
-- screen while a raid waits to begin (Raid/HudLayout), never over the game.
local Look = require("./Menu/Look")
local Rules = require("./Raid/Rules")
local Sheet = require("./Menu/Sheet")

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

-- The page in the lobby: two by two, so that the letters can be big.
function Intro.solve(width: number, height: number): Sheet.Sheet
	local sheet: Sheet.Sheet = {}
	local s = math.min(width / 1920, height / 1080)
	local function px(value: number): number
		return math.floor(value * s + 0.5)
	end
	Sheet.box(sheet, 0, 0, width, height, Look.back)
	local w, gap = px(1200), px(60)
	local x, y = math.floor((width - w) / 2), math.floor(height * 0.13)
	y = Look.words(sheet, x, y, w, s, "WELCOME TO HALVARD", { size = 84, bold = true }) + px(36)
	local column, tall = (w - gap) // 2, px(250)
	for i, card in CARDS do
		local cx, cy = x + (i - 1) % 2 * (column + gap), y + (i - 1) // 2 * tall
		Sheet.box(sheet, cx, cy, column, 1, Look.line)
		cy = Look.words(sheet, cx, cy + px(22), column, s, card.title, { size = 34, bold = true }) + px(8)
		for _, text in card.lines do
			cy = Look.words(sheet, cx, cy, column, s, text, { size = Look.head, colour = Look.dim }) + px(6)
		end
	end
	Look.button(sheet, x, y + tall * 2 + px(24), px(400), px(82), s, {
		text = "GOT IT",
		size = 38,
		main = true,
		action = { name = "back", arg = nil },
	})
	return sheet
end

return Intro
