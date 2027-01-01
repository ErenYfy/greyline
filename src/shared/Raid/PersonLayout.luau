--!strict
-- Somebody from the squad or the main menu, looked at closer: a card beside the list.
local Card = require("../Progress/Card")
local Items = require("../Items")
local Look = require("../Menu/Look")
local Page = require("../Menu/Page")
local PlayerLayout = require("../Progress/PlayerLayout")
local Sheet = require("../Menu/Sheet")

local PersonLayout = {}

local WIDTH, HIGH, ROW = 430, 78, 8

function PersonLayout.draw(
	sheet: Sheet.Sheet,
	s: number,
	x: number,
	y: number,
	card: Card.Card,
	stranger: boolean? -- not a friend on Roblox yet
)
	local function px(value: number): number
		return math.floor(value * s + 0.5)
	end
	local w, pad = px(WIDTH), px(18)
	local inside = w - pad * 2
	local first = card.soldier or card.name
	local out = if card.raids > 0 then math.floor(card.outs / card.raids * 100 + 0.5) else 0
	local facts = {
		{ Sheet.number(card.raids), "Raids" },
		{ `{out} %`, "Survived" },
		{ Sheet.number(card.enemies), "Enemies killed" },
		{ Sheet.number(card.players), "Players killed" },
		{ tostring(card.most), "Most kills in a raid" },
		{ tostring(card.streak), "Most survived in a row" },
		{ PlayerLayout.time(card.seconds), "In raids" },
		{ tostring(card.awards), "Awards" },
	}
	local gun = if card.gun then Items.get(card.gun) else nil
	local rows = #facts // 2
	local top = px(104)
	local foot = top + rows * px(HIGH + ROW) + (if gun then px(126) else px(10))
	local h = foot + (if stranger then px(66) else 0)
	-- It covers what is behind it, and a click on it closes it.
	table.insert(
		sheet,
		{
			x = x,
			y = y,
			w = w,
			h = h,
			fill = Look.back,
			line = Look.line,
			cover = true,
			action = { name = "look", arg = card.id },
		} :: Sheet.Element
	)
	Sheet.box(sheet, x, y, w, px(4), Look.bone)
	Page.fit(sheet, x + pad, y + px(16), inside - px(110), px(44), s, first, { size = 36, bold = true })
	Look.words(
		sheet,
		x + pad,
		y + px(60),
		inside,
		s,
		if first == card.name then "On Roblox by the same name" else `{card.name} on Roblox`,
		{
			size = Look.small,
			colour = Look.dim,
		}
	)
	Look.words(sheet, x + pad, y + px(14), inside, s, tostring(card.level), {
		size = 44,
		bold = true,
		align = "right",
	})
	Look.words(sheet, x + pad, y + px(60), inside, s, "Level", {
		size = Look.small,
		colour = Look.dim,
		align = "right",
	})
	local half = (inside - px(ROW)) // 2
	for i, fact in facts do
		local left = x + pad + (i - 1) % 2 * (half + px(ROW))
		local at = y + top + (i - 1) // 2 * px(HIGH + ROW)
		Look.surface(sheet, left, at, half, px(HIGH))
		Page.fit(sheet, left + px(14), at + px(5), half - px(24), px(40), s, fact[1], {
			size = 32,
			bold = true,
		})
		Look.words(sheet, left + px(14), at + px(46), half - px(20), s, fact[2], {
			size = Look.small,
			colour = Look.dim,
		})
	end
	if gun then
		local at = y + top + rows * px(HIGH + ROW)
		local high = px(108)
		Look.surface(sheet, x + pad, at, inside, high)
		Look.words(sheet, x + pad + px(14), at + px(10), inside, s, "Best with", {
			size = Look.small,
			colour = Look.dim,
		})
		Page.fit(sheet, x + pad + px(14), at + px(34), inside - px(200), px(34), s, gun.short, {
			size = 30,
			bold = true,
		})
		Look.words(sheet, x + pad + px(14), at + px(72), inside, s, `{Sheet.number(card.gunKills)} kills`, {
			size = 22,
			colour = Look.dim,
		})
		table.insert(
			sheet,
			{
				x = x + w - pad - px(190),
				y = at + px(8),
				w = px(180),
				h = high - px(16),
				picture = gun.id,
				pad = 0.04,
			} :: Sheet.Element
		)
	end
	if stranger then
		Look.button(sheet, x + pad, y + foot - px(4), inside, px(54), s, {
			text = "Add as a friend",
			middle = true,
			action = { name = "befriend", arg = card.id },
		})
	end
end

return PersonLayout
