--!strict
-- What the loading screen looks like, as plain boxes and lines of text like a
-- Menu/Sheet. It is there before anything else of the game, so it can't use the
-- menus' own files; the colours are the same (tests/loading.spec).
local Layout = {}

type Colour = { number }

export type Element = {
	x: number,
	y: number,
	w: number,
	h: number,
	fill: Colour?,
	low: Colour?, -- what the fill turns into at the bottom
	text: string?,
	size: number?,
	colour: Colour?,
	align: ("left" | "right")?,
	bold: boolean?,
	spaced: boolean?,
}

export type View = {
	width: number,
	height: number,
	place: string, -- "raid" or "hideout", or "travel" on the way to either
	step: string, -- what it is doing now
	share: number, -- 0 to 1: how much is really done
	tip: number,
	skip: boolean,
}

Layout.FONT = "rbxasset://fonts/families/TitilliumWeb.json"
Layout.FONT_SCALE = 1.27
Layout.COLOURS = {
	back = { 12, 11, 9 },
	panel = { 22, 20, 16 },
	line = { 68, 61, 46 },
	text = { 226, 220, 204 },
	dim = { 152, 143, 123 },
	accent = { 201, 165, 92 },
	accentHigh = { 226, 197, 131 },
	accentLow = { 184, 148, 76 },
} :: { [string]: Colour }

local PLACES = { raid = "HALVARD", hideout = "THE HIDEOUT", travel = "ON THE WAY" }

-- No keys in here: players can change them.
Layout.TIPS = {
	"You take what you are wearing. Everything in your stash stays safe at home.",
	"Slow and low is quiet.",
	"What you carry is yours once you are out.",
	"If you die you lose what you had on you, except what is in your secure container.",
	"Search crates, shelves and bodies. Others do the same.",
	"Talk to your squad, but remember that enemies hear it too.",
	"Look at how full your magazine is before you open a door.",
	"Know your way out before you go looking for things.",
}

function Layout.solve(view: View): { Element }
	local c = Layout.COLOURS
	local width, height = view.width, view.height
	local s = math.max(0.5, math.min(width / 1920, height / 1080))
	local function px(value: number): number
		return math.floor(value * s + 0.5)
	end
	local sheet: { Element } = {}
	local function text(x: number, y: number, w: number, words: string, size: number, more: { [string]: any })
		local high = math.max(12, size * s) -- readable on a phone too
		local line: any = { x = x, y = y, w = w, h = math.ceil(high * Layout.FONT_SCALE) + 3 }
		line.text, line.size, line.colour = words, high, c.text
		for key, value in more do
			line[key] = value
		end
		table.insert(sheet, line)
	end
	local left, wide = px(120), width - px(240)

	table.insert(sheet, { x = 0, y = 0, w = width, h = height, fill = c.panel, low = c.back })
	-- The gold corner of the menus, big.
	local long, thick = px(46), math.max(2, px(4))
	local top = height // 2 - px(130)
	table.insert(sheet, { x = left, y = top, w = long, h = thick, fill = c.accent })
	table.insert(sheet, { x = left, y = top, w = thick, h = long, fill = c.accent })
	text(left + px(26), top + px(20), wide, "GREYLINE", 74, { bold = true, spaced = true })
	text(
		left + px(30),
		top + px(126),
		wide,
		PLACES[view.place] or "",
		24,
		{ colour = c.accent, spaced = true }
	)

	local bar = height - px(120)
	local tip = Layout.TIPS[(view.tip - 1) % #Layout.TIPS + 1]
	text(left, bar - px(112), wide, tip, 19, { colour = c.dim })
	text(left, bar - px(44), wide * 0.7, view.step, 19, {})
	local share = math.clamp(view.share, 0, 1)
	text(left, bar - px(44), wide, `{math.floor(share * 100 + 0.5)} %`, 19, { align = "right", bold = true })
	table.insert(sheet, { x = left, y = bar, w = wide, h = px(6), fill = c.line })
	table.insert(sheet, {
		x = left,
		y = bar,
		w = math.floor(wide * share + 0.5),
		h = px(6),
		fill = c.accentHigh,
		low = c.accentLow,
	})
	text(left, bar + px(22), wide, if view.skip then "Press anything to go on without waiting" else "", 17, {
		colour = c.dim,
		align = "right",
	})
	return sheet
end

return Layout
