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
	text: string?,
	size: number?,
	colour: Colour?,
	align: ("left" | "right")?,
	bold: boolean?,
	look: boolean?, -- for the previews: in the letters of the menus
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

Layout.FONT = "rbxasset://fonts/families/RobotoCondensed.json"
Layout.COLOURS = {
	back = { 9, 10, 11 },
	line = { 66, 71, 72 },
	text = { 224, 225, 218 },
	dim = { 156, 161, 158 },
	bone = { 214, 214, 203 },
} :: { [string]: Colour }

local PLACES = { raid = "Halvard", hideout = "The hideout", travel = "On the way" }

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
		local line: any = { x = x, y = y, w = w, h = math.ceil(high * 1.2) }
		line.text, line.size, line.colour, line.look = words, high, c.text, true
		for key, value in more do
			line[key] = value
		end
		table.insert(sheet, line)
	end
	local left, wide = px(120), width - px(240)

	table.insert(sheet, { x = 0, y = 0, w = width, h = height, fill = c.back })
	-- Where the name of the game stands in the main menu too, only bigger.
	local top = height // 2 - px(120)
	text(left, top, wide, "GREYLINE", 104, { bold = true })
	text(left, top + px(128), wide, PLACES[view.place] or "", 38, { colour = c.dim })

	local bar = height - px(130)
	local tip = Layout.TIPS[(view.tip - 1) % #Layout.TIPS + 1]
	text(left, bar - px(118), wide, tip, 28, { colour = c.dim })
	text(left, bar - px(48), wide * 0.7, view.step, 28, {})
	local share = math.clamp(view.share, 0, 1)
	text(left, bar - px(48), wide, `{math.floor(share * 100 + 0.5)} %`, 28, { align = "right", bold = true })
	table.insert(sheet, { x = left, y = bar, w = wide, h = px(6), fill = c.line })
	table.insert(sheet, {
		x = left,
		y = bar,
		w = math.floor(wide * share + 0.5),
		h = px(6),
		fill = c.bone,
	})
	text(left, bar + px(24), wide, if view.skip then "Press anything to go on without waiting" else "", 25, {
		colour = c.dim,
		align = "right",
	})
	return sheet
end

return Layout
