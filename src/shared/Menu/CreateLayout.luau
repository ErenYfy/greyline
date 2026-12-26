--!strict
-- The first screen of a new player: they name their soldier and pick a face,
-- skin, hair and beard. The soldier stands on the right, close (Menu/Set.FACE).
local Look = require("./Look")
local Looks = require("../Wear/Looks")
local Sheet = require("./Sheet")

export type Screen = {
	width: number,
	height: number,
	look: Looks.Look,
	name: string, -- what is typed so far
	problem: string?, -- what is wrong with the name
	waiting: boolean?, -- the server is looking at it
}

local CreateLayout = {}

local EDGE, WIDE = 84, 600
local LABEL = 178 -- width of the words before each row
local ROW, GAP = 56, 14

function CreateLayout.scale(width: number, height: number): number
	return math.min(width / 1920, height / 1080)
end

-- Where the name is typed; the box itself is made by client/CreateScreen.
function CreateLayout.field(width: number, height: number): { x: number, y: number, w: number, h: number }
	local s = CreateLayout.scale(width, height)
	return { x = (EDGE + LABEL) * s, y = 238 * s, w = (WIDE - LABEL) * s, h = ROW * s }
end

local function label(sheet: Sheet.Sheet, y: number, s: number, text: string, quiet: boolean?)
	Look.words(sheet, EDGE * s, y + 13 * s, LABEL * s, s, text, {
		colour = Look.dim,
		fade = if quiet then 0.35 else nil,
	})
end

-- One of a list, with an arrow on both sides.
local function pick(
	sheet: Sheet.Sheet,
	y: number,
	s: number,
	text: string,
	key: string,
	list: { Looks.Choice },
	id: string
)
	label(sheet, y, s, text)
	local x, w, h = (EDGE + LABEL) * s, (WIDE - LABEL) * s, ROW * s
	local arrow = 62 * s
	Look.surface(sheet, x, y, w, h)
	for _, side in { { x = x, by = -1, text = "<" }, { x = x + w - arrow, by = 1, text = ">" } } do
		Look.button(sheet, side.x, y, arrow, h, s, {
			text = side.text,
			size = 34,
			middle = true,
			action = { name = "step", arg = { key = key, by = side.by } },
		})
	end
	Look.words(sheet, x + arrow, y + 11 * s, w - arrow * 2, s, Looks.nameOf(list, id), {
		size = 28,
		bold = true,
		align = "middle",
	})
	for i, choice in list do
		if choice.id == id then
			Look.words(sheet, x + arrow, y + 17 * s, w - arrow * 2 - 12 * s, s, `{i}/{#list}`, {
				size = Look.small,
				colour = Look.dim,
				align = "right",
			})
		end
	end
end

local function colours(
	sheet: Sheet.Sheet,
	y: number,
	s: number,
	text: string,
	key: string,
	list: { Looks.Colour },
	now: number,
	off: boolean?
)
	label(sheet, y, s, text, off)
	local x, w = (EDGE + LABEL) * s, (WIDE - LABEL) * s
	local gap = 8 * s
	local each = (w - gap * (#list - 1)) / #list
	for i, colour in list do
		local at = x + (i - 1) * (each + gap)
		local on = i == now and not off
		table.insert(
			sheet,
			{
				x = at,
				y = y,
				w = each,
				h = (ROW - 10) * s,
				fill = colour,
				fade = if off then 0.75 else nil,
				line = if on then Look.bone else Look.line,
				action = if on or off then nil else { name = "colour", arg = { key = key, to = i } },
			} :: Sheet.Element
		)
		if on then
			Sheet.box(sheet, at, y + (ROW - 5) * s, each, 5 * s, Look.bone)
		end
	end
end

function CreateLayout.solve(screen: Screen): Sheet.Sheet
	local sheet: Sheet.Sheet = {}
	local s = CreateLayout.scale(screen.width, screen.height)
	local x, w = EDGE * s, WIDE * s
	local look = screen.look
	-- The left side gets darker, so the words are easy to read.
	table.insert(
		sheet,
		{
			x = 0,
			y = 0,
			w = 1000 * s,
			h = screen.height,
			fill = Look.back,
			fades = "right",
		} :: Sheet.Element
	)
	Look.words(sheet, x, 74 * s, w, s, "YOUR SOLDIER", { size = 76, bold = true })
	Look.words(sheet, x, 168 * s, w, s, "Who goes into Halvard?", { colour = Look.dim })

	local field = CreateLayout.field(screen.width, screen.height)
	local y = field.y
	label(sheet, y, s, "Name")
	table.insert(
		sheet,
		{
			x = field.x,
			y = y,
			w = field.w,
			h = field.h,
			fill = Look.cell,
			line = if screen.problem then Look.bad else Look.bone,
		} :: Sheet.Element
	)
	y += field.h + 4 * s
	Look.words(
		sheet,
		field.x,
		y,
		field.w,
		s,
		screen.problem or `{Looks.SHORTEST} to {Looks.LONGEST} letters. Other players see it`,
		{ size = Look.small, colour = if screen.problem then Look.bad else Look.dim }
	)
	y += 42 * s
	local bare = look.hair == "none" and look.beard == "none"
	local down = (ROW + GAP) * s
	pick(sheet, y, s, "Face", "face", Looks.faces, look.face)
	colours(sheet, y + down, s, "Skin", "skin", Looks.skins, look.skin)
	pick(sheet, y + down * 2, s, "Hair", "hair", Looks.hairs, look.hair)
	pick(sheet, y + down * 3, s, "Beard", "beard", Looks.beards, look.beard)
	colours(sheet, y + down * 4, s, "Hair color", "tone", Looks.tones, look.tone, bare)
	-- There are no voices yet; the row says so instead of being missing later.
	y += down * 5
	label(sheet, y, s, "Voice", true)
	table.insert(
		sheet,
		{
			x = field.x,
			y = y,
			w = field.w,
			h = ROW * s,
			fill = Look.panel,
			fade = 0.5,
			line = Look.line,
		} :: Sheet.Element
	)
	Look.words(sheet, field.x, y + 14 * s, field.w, s, "Comes later", {
		size = 23,
		colour = Look.dim,
		align = "middle",
	})

	local foot, h = screen.height - 56 * s, 84 * s
	local small = 190 * s
	Look.button(sheet, x, foot - h, small, h, s, {
		text = "Random",
		size = 30,
		middle = true,
		action = { name = "random" } :: any,
	})
	local ready = not screen.waiting and Looks.name(screen.name) ~= nil
	Look.button(sheet, x + small + 12 * s, foot - h, w - small - 12 * s, h, s, {
		text = if screen.waiting then "ONE MOMENT" else "CONTINUE",
		size = 40,
		main = true,
		middle = true,
		action = if ready then { name = "make" } :: any else nil,
	})
	-- On a strip of its own: the clothes behind it have every colour.
	local wide, high = 170 * s, 40 * s
	local middle, top = screen.width * 0.66, foot - 40 * s
	table.insert(
		sheet,
		{ x = middle - wide / 2, y = top, w = wide, h = high, fill = Look.back, fade = 0.25 } :: Sheet.Element
	)
	Look.words(sheet, middle - wide / 2, top + 8 * s, wide, s, "Drag to turn", {
		size = Look.small,
		align = "middle",
	})
	return sheet
end

return CreateLayout
