--!strict
-- The main menu, on top of your soldier (Menu/Set): what you can do on the left,
-- who you are and what waits for you on the right. "Enter the raid" leads to the
-- pages of Raid/GoLayout.
local GoLayout = require("./GoLayout")
local Going = require("./Going")
local SquadLayout = require("./SquadLayout")
local Zoom = require("../Menu/Zoom")
local Injuries = require("../Health/Injuries")
local Levels = require("../Progress/Levels")
local Look = require("../Menu/Look")
local Sheet = require("../Menu/Sheet")

export type Person = Going.Person
export type Member = Going.Member
export type View = Going.View
export type Screen = Going.Screen

local LobbyLayout = {}

local EDGE = 84 -- free on both sides
local LEFT, RIGHT = 600, 440 -- how wide the two columns are

-- One column of the screen, at scale `s`.
type Column = { x: number, y: number, w: number, bottom: number, s: number }

-- Every page, big.
local function home(sheet: Sheet.Sheet, view: View?, screen: Screen, at: Column)
	local s = at.s
	local x = at.x
	Look.words(sheet, x, 74 * s, at.w, s, "GREYLINE", { size = 92, bold = true })
	local queue = view and view.queue
	local y, tall = 256 * s, 92 * s
	local text, note = "ENTER THE RAID", nil :: string?
	if queue then
		text = if Going.leaving(view :: View, screen.now)
			then "LEAVING NOW"
			else `RAID LEAVES IN {Sheet.clock(queue.leavesAt - screen.now)}`
	elseif view and #view.squad > 1 then
		note = `Squad of {#view.squad}`
	end
	Look.button(sheet, x, y, at.w - 60 * s, tall, s, {
		text = text,
		note = note,
		noteColour = Look.ink,
		size = 48,
		main = true,
		action = { name = "step", arg = "who" },
	})
	y += tall + 22 * s
	for _, page in Look.pages do
		Look.button(sheet, x, y, at.w - 60 * s, 72 * s, s, {
			text = page.text,
			size = 44,
			bare = true,
			action = { name = "go", arg = page.page },
		})
		local waits = screen.notes[page.page]
		if waits then
			local after = x + 40 * s + Look.width(page.text, 44, s)
			Look.words(sheet, after, y + 24 * s, 200 * s, s, waits, { size = 26, colour = Look.amber })
		end
		y += 76 * s
	end
	local wide = 134 * s
	y = at.bottom - 48 * s
	for i, page in Look.more do
		local waits = screen.notes[page.page]
		if waits then
			Look.words(sheet, x + (i - 1) * wide + 18 * s, y - 24 * s, wide, s, waits, {
				size = Look.small,
				colour = Look.amber,
			})
		end
		Look.button(sheet, x + (i - 1) * wide, y, wide - 6 * s, 48 * s, s, {
			text = page.text,
			size = 26,
			bare = true,
			quiet = true,
			action = { name = "go", arg = page.page },
		})
	end
end

-- Who you are, top right. Returns where the next thing can start.
local function you(sheet: Sheet.Sheet, screen: Screen, at: Column): number
	local s = at.s
	local y = 74 * s
	if screen.name then
		y = Look.words(sheet, at.x, y, at.w, s, screen.name, { size = 34, bold = true, align = "right" })
	end
	if screen.money then
		y = Look.words(
			sheet,
			at.x,
			y,
			at.w,
			s,
			`{Sheet.number(screen.money)} Marks`,
			{ size = 28, align = "right" }
		)
	end
	if screen.xp then
		local now = Levels.of(screen.xp)
		local value = if now.needed > 0
			then `{Sheet.number(now.into)} / {Sheet.number(now.needed)}`
			else "Highest"
		local share = if now.needed > 0 then now.into / now.needed else 1
		y = Look.meter(
			sheet,
			at.x + 120 * s,
			y + 6 * s,
			at.w - 120 * s,
			s,
			`Level {now.level}`,
			value,
			share,
			Look.bone
		)
	end
	return y + 40 * s
end

local HEALTH = 216 -- how tall the block for injuries is
local SHOWN = 3 -- injuries in words, the worst

local function health(sheet: Sheet.Sheet, screen: Screen, at: Column): boolean
	local hurt = screen.injuries
	if hurt == nil then
		return false
	end
	local state = Injuries.now(hurt.state, screen.now, hurt.speed)
	local words = Injuries.words(state)
	if #words == 0 then
		return false
	end
	local s = at.s
	local minutes = math.ceil(Injuries.left(hurt.state, screen.now, hurt.speed) / 60)
	local x, y, w = at.x, at.bottom - HEALTH * s, at.w
	Look.surface(sheet, x, y, w, HEALTH * s)
	x, w = x + 18 * s, w - 36 * s
	y = Look.heading(sheet, x, y + 12 * s, w, s, "Injured", `Heals in {minutes} min`)
	local line = table.concat(words, ", ", 1, math.min(SHOWN, #words))
	y = Look.words(sheet, x, y, w, s, line, { size = 23, colour = Look.bad })
	local more = #words - SHOWN
	local rest = if more > 0 then `and {more} more. You go in like this` else "You go into the raid like this"
	Look.words(sheet, x, y + 2 * s, w, s, rest, { size = 22, colour = Look.dim })
	local price = Injuries.price(state)
	local can = screen.money ~= nil and screen.money >= price
	Look.button(sheet, x, at.bottom - 74 * s, w, 56 * s, s, {
		text = "Treat everything",
		note = `{Sheet.number(price)} Marks`,
		action = if can then { name = "treat", arg = nil } else nil,
	})
	return true
end

-- Somebody who has never been in a raid: the way in that costs nothing.
local function first(sheet: Sheet.Sheet, view: View, screen: Screen, at: Column, y: number): number
	local ready = view.drifter ~= nil and view.drifter.readyAt <= screen.now
	if screen.xp ~= 0 or not ready or not Going.alone(view) or view.queue then
		return y
	end
	local s = at.s
	local h = 226 * s
	Look.surface(sheet, at.x, y, at.w, h)
	local x, w = at.x + 18 * s, at.w - 36 * s
	local under = Look.words(sheet, x, y + 12 * s, w, s, "Your first raid", { size = 28, bold = true })
		+ 4 * s
	for _, line in
		Look.lines(
			"Go in as a drifter. The gear is theirs, so you have nothing to lose, and what you bring out is yours.",
			w,
			23,
			s
		)
	do
		under = Look.words(sheet, x, under, w, s, line, { size = 23, colour = Look.dim })
	end
	Look.button(sheet, x, y + h - 68 * s, w, 54 * s, s, {
		text = "Try it as a drifter",
		middle = true,
		action = { name = "first", arg = nil },
	})
	return y + h + 20 * s
end

function LobbyLayout.solve(view: View?, screen: Screen): Sheet.Sheet
	if view and screen.step then
		return GoLayout.solve(view, screen)
	end
	local sheet: Sheet.Sheet = {}
	local width, height = screen.width, screen.height
	local s = math.min(width / 1920, height / 1080)
	-- Darker where the words are; your soldier stands in the light.
	local function dark(x: number, w: number, fade: number, fades: "left" | "right")
		table.insert(
			sheet,
			{ x = x, y = 0, w = w, h = height, fill = Look.back, fade = fade, fades = fades } :: Sheet.Element
		)
	end
	dark(0, width * 0.56, 0.02, "right")
	dark(0, width * 0.36, 0.35, "right")
	dark(width * 0.72, width * 0.28, 0.15, "left")
	local left: Column = { x = EDGE * s, y = 74 * s, w = LEFT * s, bottom = height - 56 * s, s = s }
	local right: Column =
		{ x = width - (EDGE + RIGHT) * s, y = 74 * s, w = RIGHT * s, bottom = height - 64 * s, s = s }
	home(sheet, view, screen, left)
	if screen.notice then
		Look.words(sheet, left.x, 216 * s, left.w, s, screen.notice, { colour = Look.bad })
	end
	local y = you(sheet, screen, right)
	if health(sheet, screen, right) then
		right.bottom -= (HEALTH + 28) * s
	end
	if view then
		y = first(sheet, view, screen, right, y)
		SquadLayout.invites(sheet, view, right.x, y, right.w, right.bottom, s)
	end
	return sheet
end

-- An invite over any other page: in the strip at the top, behind the tabs, or in
-- the one at the foot where the steps of going in fill the top.
function LobbyLayout.invite(view: View, width: number, height: number, steps: boolean?): Sheet.Sheet
	local sheet: Sheet.Sheet = {}
	local s = Zoom.scale(width, height) -- the pages under it are as big as that too
	local w, h = 640 * s, (Look.NAV - 8) * s
	if steps then
		SquadLayout.invite(sheet, view, (width - w) / 2, height - (GoLayout.FOOT * s + h) / 2, w, h, s)
	else
		SquadLayout.invite(sheet, view, 566 * s, 4 * s, w, h, s)
	end
	return sheet
end

return LobbyLayout
