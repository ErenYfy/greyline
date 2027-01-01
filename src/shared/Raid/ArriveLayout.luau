--!strict
-- From Start until one can move: the name of the place, big, and at the foot what
-- is being waited for. The lobby (Raid/GoLayout) and the raid (Raid/HudLayout) use
-- the same pieces in the same places, and src/first looks like them too. Then, for
-- a few seconds after the raid began, where and when one is.
local Look = require("../Menu/Look")
local Sheet = require("../Menu/Sheet")

local ArriveLayout = {}

ArriveLayout.EDGE = 84 -- free at the sides, at 1920 x 1080
local FULL, COME, GO = 7, 0.8, 1.4 -- seconds the last words stay, and how they come and go
local FOOT = 120 -- how high the words at the foot are

local function px(value: number, s: number): number
	return math.floor(value * s + 0.5)
end

-- Darker at the left and the foot, where the words are.
function ArriveLayout.shade(sheet: Sheet.Sheet, width: number, height: number)
	local function dark(y: number, w: number, h: number, fade: number, fades: "right" | "up")
		table.insert(
			sheet,
			{ x = 0, y = y, w = w, h = h, fill = Look.back, fade = fade, fades = fades } :: Sheet.Element
		)
	end
	dark(0, width * 0.62, height, 0.02, "right")
	dark(0, width * 0.4, height, 0.3, "right")
	dark(height * 0.55, width, height * 0.45, 0.05, "up")
end

-- Returns where the next thing can start.
function ArriveLayout.title(
	sheet: Sheet.Sheet,
	x: number,
	y: number,
	w: number,
	s: number,
	place: string,
	when: string,
	fade: number?
): number
	y = Look.words(sheet, x, y, w, s, string.upper(place), { size = 100, bold = true, fade = fade })
	return Look.words(sheet, x, y - px(4, s), w, s, when, { size = 34, colour = Look.dim, fade = fade })
end

export type Wait = {
	doing: string, -- what happens right now
	note: string,
	clock: number, -- seconds
	clockNote: string,
	share: number, -- 0 to 1
}

-- What it waits for, over a bar across the whole screen that ends at `bottom`.
function ArriveLayout.wait(
	sheet: Sheet.Sheet,
	x: number,
	right: number,
	bottom: number,
	width: number,
	s: number,
	wait: Wait
)
	local w = (right - x) / 2
	local y = bottom - px(FOOT, s)
	Look.words(sheet, x, y, w, s, wait.doing, { size = 38, bold = true })
	Look.words(sheet, x, y + px(50, s), w, s, wait.note, { size = Look.head, colour = Look.dim })
	Look.words(sheet, x + w, y - px(8, s), w, s, Sheet.clock(wait.clock), {
		size = 62,
		bold = true,
		align = "right",
	})
	Look.words(sheet, x + w, y + px(60, s), w, s, wait.clockNote, { colour = Look.dim, align = "right" })
	local thick = math.max(3, px(6, s))
	Sheet.box(sheet, 0, bottom - thick, width, thick, Look.line, 0.3)
	Sheet.box(sheet, 0, bottom - thick, width * math.clamp(wait.share, 0, 1), thick, Look.bone)
end

-- On black, when what stands around you takes its time.
function ArriveLayout.slow(
	sheet: Sheet.Sheet,
	x: number,
	height: number,
	s: number,
	got: number?,
	all: number?
)
	local y = height - px(FOOT, s)
	local here, sum = got or 0, all or 0
	Look.words(sheet, x, y, px(1200, s), s, "Getting the street ready", { size = 38, bold = true })
	local words = if sum == 0
		then "This takes longer than usual"
		elseif here < sum then `{here} of {sum}`
		else "Almost there"
	Look.words(sheet, x, y + px(50, s), px(1200, s), s, words, { size = Look.head, colour = Look.dim })
	if sum > 0 then
		local w, h = px(420, s), math.max(2, px(4, s))
		Sheet.box(sheet, x, y + px(92, s), w, h, Look.line)
		Sheet.box(sheet, x, y + px(92, s), math.floor(w * here / sum), h, Look.bone)
	end
end

-- How far those words are gone, 0 to 1, so many seconds after the raid began.
function ArriveLayout.gone(since: number): number
	local come = math.clamp(since / COME, 0, 1)
	local go = math.clamp((since - FULL) / GO, 0, 1)
	return math.max(1 - come, go)
end

-- Unix time as "30 December".
local MONTHS = {
	"January",
	"February",
	"March",
	"April",
	"May",
	"June",
	"July",
	"August",
	"September",
	"October",
	"November",
	"December",
}
function ArriveLayout.date(unix: number): string
	local day: any = os.date("!*t", math.floor(unix))
	return `{day.day} {MONTHS[day.month]}`
end

-- `lines` are the place, the time, the date and who one is. No box: they stand
-- on the street itself, off the hands and the gun.
function ArriveLayout.arrived(
	sheet: Sheet.Sheet,
	x: number,
	y: number,
	s: number,
	place: string,
	lines: { string },
	gone: number
)
	local title, row = 64, 36
	local wide = Look.width(string.upper(place), title, s)
	for _, line in lines do
		wide = math.max(wide, Look.width(line, Look.head, s))
	end
	local h = px(title * 1.2 + #lines * row, s)
	Look.shade(sheet, 0, y - px(30, s), (x + wide) * 1.5, h + px(60, s), "right", gone)
	Sheet.box(sheet, x, y + px(8, s), math.max(3, px(5, s)), h - px(8, s), Look.bone, gone)
	x += px(24, s)
	y = Look.words(sheet, x, y, wide + px(60, s), s, string.upper(place), {
		size = title,
		bold = true,
		fade = gone,
	})
	for i, line in lines do
		Look.words(sheet, x, y + (i - 1) * px(row, s), wide + px(60, s), s, line, {
			size = Look.head,
			colour = Look.text,
			fade = gone,
		})
	end
end

return ArriveLayout
