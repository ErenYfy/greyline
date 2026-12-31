--!strict
-- What a new player is told: four cards in the lobby, once. The keys stand on the
-- screen while a raid waits to begin (Raid/HudLayout), never over the game.
local Items = require("./Items")
local Look = require("./Menu/Look")
local LootRoll = require("./Inventory/LootRoll")
local Rules = require("./Raid/Rules")
local Sheet = require("./Menu/Sheet")

local Intro = {}

type Card = { title: string, picture: string, text: string, key: string? }

local CARDS: { Card } = {
	{
		title = "Go in",
		picture = "ar556_sentry",
		text = "You take what you're wearing. Everything in your stash stays safe at home.",
	},
	{
		title = "Find things",
		picture = "electric_motor",
		text = "Search crates, shelves and bodies. Others do the same, and the people who live here don't want you around.",
	},
	{
		title = "Get out",
		picture = "pocket_compass",
		text = `You have {Rules.LENGTH // 60} minutes to reach a way out. Not all of them are open.`,
		key = "Time and ways out",
	},
	{
		title = "If you die",
		picture = "secure_box_s",
		text = "What you had on you stays there, except what is in your secure box. Insurance can bring things back.",
	},
}

Intro.PICTURES = {} :: { string }
for _, card in CARDS do
	table.insert(Intro.PICTURES, card.picture)
end

-- `key` is what this player has "[O]" on, written the same way. While it `waits`
-- for its pictures there are only the first words.
function Intro.solve(width: number, height: number, key: string?, waits: boolean?): Sheet.Sheet
	local sheet: Sheet.Sheet = {}
	local s = math.min(width / 1920, height / 1080)
	local function px(value: number): number
		return math.floor(value * s + 0.5)
	end
	-- Dark behind the words; your soldier stands right of them (Menu/Set).
	local dark = math.floor(width * 0.52)
	Sheet.box(sheet, 0, 0, dark, height, Look.back, 0.1)
	table.insert(
		sheet,
		{
			x = dark,
			y = 0,
			w = math.floor(width * 0.26),
			h = height,
			fill = Look.back,
			fade = 0.1,
			fades = "right",
		} :: Sheet.Element
	)
	local w, gap = px(1120), px(20)
	local x, y = px(96), math.floor(height * 0.12)
	y = Look.words(sheet, x, y, w, s, "WELCOME TO HALVARD", { size = 84, bold = true })
	y = Look.words(
		sheet,
		x,
		y,
		w,
		s,
		"A mining town that was closed off. What is left in it is worth a lot.",
		{
			size = Look.head,
			colour = Look.dim,
		}
	) + px(34)
	if waits then
		return sheet
	end
	local column = (w - gap) // 2
	local picture, pad = px(236), px(20)
	local wide = column - picture - pad * 2
	-- As high as the longest of the four needs.
	local texts, most = {}, 5
	for i, card in CARDS do
		texts[i] = Look.lines(card.text, wide, 27, s)
		most = math.max(most, #texts[i])
	end
	local tall = px(80) + most * px(37)
	for i, card in CARDS do
		local cx, cy = x + (i - 1) % 2 * (column + gap), y + (i - 1) // 2 * (tall + gap)
		Look.surface(sheet, cx, cy, column, tall)
		local def = Items.get(card.picture)
		if def then
			Look.tile(sheet, cx, cy, picture, tall, s, {
				picture = def.id,
				sort = LootRoll.sort(def),
				name = "",
			})
		end
		local left = cx + picture + pad
		cy = Look.words(sheet, left, cy + px(14), wide, s, `{i}  {card.title}`, { size = 32, bold = true })
			+ px(6)
		for _, text in texts[i] do
			cy = Look.words(sheet, left, cy, wide, s, text, { size = 27, colour = Look.dim }) + px(2)
		end
		if card.key then
			local cap = string.match(key or "[O]", "%[(.-)%]") or "O"
			local room = Look.width(card.key, Look.small, s)
				+ Look.width(cap, Look.small, s)
				+ px(26 + 18 + 8)
			Look.keys(sheet, left + room, cy + px(14), px(34), s, { { key = cap, text = card.key } })
		end
	end
	Look.button(sheet, x, y + (tall + gap) * 2 + px(16), px(400), px(78), s, {
		text = "GOT IT",
		size = 38,
		main = true,
		middle = true,
		action = { name = "back", arg = nil },
	})
	return sheet
end

return Intro
