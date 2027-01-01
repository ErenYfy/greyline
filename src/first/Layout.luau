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
	place: string, -- "raid" or "hideout"
	travel: boolean?, -- on the way there, still in the other one
	passed: number, -- seconds so far
	step: string, -- what it is doing now
	share: number, -- 0 to 1: how much is really done
	tip: number,
	skip: boolean,
	news: string?, -- the server says what holds it up
}

Layout.SLOW = 15 -- seconds after which it says that it takes long

local SWEEP = 2.6 -- seconds the light at the foot takes from left to right
local LIGHT = 0.18 -- of the width

Layout.FONT = "rbxasset://fonts/families/RobotoCondensed.json"
Layout.COLOURS = {
	back = { 9, 10, 11 },
	line = { 66, 71, 72 },
	text = { 224, 225, 218 },
	dim = { 156, 161, 158 },
	bone = { 214, 214, 203 },
} :: { [string]: Colour }

-- The big words and the ones under them. The raid is where Raid/Grounds sends
-- people now (tests/loading.spec).
Layout.PLACES = {
	raid = { "LOWER TOWN", "Halvard" },
	hideout = { "GREYLINE", "The hideout" },
} :: { [string]: { string } }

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
	"A green lamp marks a way out.",
	"Red smoke marks a supply crate. Everybody in town was told about it.",
	"The name of a key says which door it fits.",
	"An electric lock needs the town's power. Look for the Signal Box.",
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
	local left = px(84)
	local wide = width - left * 2

	table.insert(sheet, { x = 0, y = 0, w = width, h = height, fill = c.back })
	-- All of it stands where the page after it has the same (Raid/ArriveLayout).
	local names = Layout.PLACES[view.place] or Layout.PLACES.hideout
	local top = px(76)
	text(left, top, wide, names[1], 100, { bold = true })
	text(left, top + px(116), wide, names[2], 34, { colour = c.dim })

	local bar = height - px(6)
	local tip = Layout.TIPS[(view.tip - 1) % #Layout.TIPS + 1]
	text(left, bar - px(220), wide, tip, 28, { colour = c.dim })
	local share = math.clamp(view.share, 0, 1)
	local half = wide // 2
	text(left, bar - px(114), half, view.step, 38, { bold = true })
	local note = if view.news
		then view.news
		elseif view.skip then "Press anything to go on without waiting"
		elseif view.passed > Layout.SLOW then "This takes longer than usual. Your gear is safe"
		else ""
	text(left, bar - px(64), half, note, 28, { colour = c.dim })
	-- On the way nobody knows how far it is.
	local percent = if view.travel then "" else `{math.floor(share * 100 + 0.5)} %`
	text(left + half, bar - px(122), half, percent, 62, {
		align = "right",
		bold = true,
	})
	local passed = math.floor(view.passed)
	local clock = if view.travel then "" else string.format("%d:%02d", passed // 60, passed % 60)
	text(left + half, bar - px(54), half, clock, 25, {
		colour = c.dim,
		align = "right",
	})
	table.insert(sheet, { x = 0, y = bar, w = width, h = height - bar, fill = c.line })
	local from, long = 0, share
	if view.travel then
		-- So that it doesn't look stuck.
		local at = (view.passed / SWEEP) % 1 * (1 + LIGHT) - LIGHT
		from = math.max(0, at)
		long = math.min(1, at + LIGHT) - from
	end
	table.insert(sheet, {
		x = math.floor(width * from + 0.5),
		y = bar,
		w = math.floor(width * long + 0.5),
		h = height - bar,
		fill = c.bone,
	})
	return sheet
end

return Layout
