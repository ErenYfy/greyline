--!strict
-- The main menu, on top of your soldier (Menu/Set): what you can do on the left,
-- who you are and what waits for you on the right. "Enter the raid" leads to the
-- pages of Raid/GoLayout.
local Ahead = require("../Progress/Ahead")
local Early = require("../Progress/Early")
local GoLayout = require("./GoLayout")
local Going = require("./Going")
local SquadLayout = require("./SquadLayout")
local Zoom = require("../Menu/Zoom")
local Inventory = require("../Inventory")
local Items = require("../Items")
local Levels = require("../Progress/Levels")
local Letters = require("../Menu/Letters")
local Look = require("../Menu/Look")
local Page = require("../Menu/Page")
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
		local said, waits = Going.squad(view)
		note = said
		text = if waits then "GET READY" else text
	elseif view and screen.friends and #screen.friends > 0 then
		local friends = screen.friends
		note = if #friends == 1 then `{friends[1].name} is playing` else `{#friends} friends are playing`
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
	for _, page in Look.big() do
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
	local left = x
	y = at.bottom - 48 * s
	for _, page in Look.more do
		-- As wide as its word in the game's letters, or the longest is cut off.
		local wide = math.ceil(Letters.width(page.text, 26 * s) * 1.04 + 46 * s)
		local waits = screen.notes[page.page]
		if waits then
			Look.words(sheet, left + 18 * s, y - 24 * s, wide, s, waits, {
				size = Look.small,
				colour = Look.amber,
			})
		end
		Look.button(sheet, left, y, wide, 48 * s, s, {
			text = page.text,
			size = 26,
			bare = true,
			quiet = true,
			action = { name = "go", arg = page.page },
		})
		left += wide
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
		local next = Ahead.after(now.level)
		if next then
			y = Look.words(sheet, at.x, y + 6 * s, at.w, s, next.text, {
				size = Look.small,
				colour = Look.dim,
				align = "right",
			})
		end
	end
	return y + 40 * s
end

type Card = { title: string, text: string, button: string?, action: Sheet.Action? }

local function given(item: Items.Item): boolean
	local def = Items.get(item.id)
	return item.issued == true and def ~= nil and def.gun ~= nil
end

-- The one thing worth knowing now, for whoever wouldn't find it: what a drifter
-- brought, why there is gear again after losing it all, or the way in that costs
-- nothing for somebody who has never been in a raid.
local function advice(view: View, screen: Screen): Card?
	local ready = view.drifter ~= nil and view.drifter.readyAt <= screen.now
	local brought = screen.brought or 0
	local ahead: Going.Member? = nil
	for _, member in view.squad do
		ahead = if member.id == view.follow then member else ahead
	end
	if view.queue then
		return nil
	elseif ahead then
		local who = ahead.soldier or ahead.name
		return {
			title = "Your squad is in another lobby",
			text = `{who} came home to another one. Go there, and you can play on together.`,
			button = `Go to {who}`,
			action = { name = "follow", arg = nil },
		}
	elseif screen.touch then
		return {
			title = "Raids don't work on a phone yet",
			text = "You need a keyboard and mouse, or a controller. Everything at home works by touch.",
		}
	elseif brought > 0 then
		return {
			title = "Your drifter got out",
			text = if brought == 1
				then "One thing they carried is yours now."
				else `{brought} things they carried are yours now.`,
			button = "See what it is",
			action = { name = "letter", arg = "drifter" },
		}
	elseif screen.fell and screen.person and Inventory.walk(screen.person, given) then
		return {
			title = "You have gear again",
			text = "A rifle, a vest and medicine, free whenever you have no gun left.",
		}
	elseif screen.xp == 0 and ready and Going.alone(view) then
		return {
			title = "Your first raid",
			text = "Go in as a drifter. The gear is theirs, so you have nothing to lose, and what you bring out is yours.",
			button = "Try it as a drifter",
			action = { name = "first", arg = nil },
		}
	end
	local next: Early.Step = screen.early or {}
	local room, sale = next.room, next.sale
	if room then
		return {
			title = if next.first then "Your first room" else "Your next room",
			text = if next.first
				then "You have everything it takes. Rooms in your hideout make things and help you in raids."
				else "You have everything it takes.",
			button = `Build: {room.name}`,
			action = { name = "room", arg = room.id },
		}
	elseif sale then
		local what = if #sale.uids == 1 then "one thing" else `{#sale.uids} things`
		local why = if sale.currency == "Crowns"
			then "You get Crowns, and can change them into Marks there too."
			elseif #sale.uids == 1 then "Your hideout doesn't need it yet."
			else "Your hideout doesn't need them yet."
		return {
			title = "Sell what you found",
			text = `{sale.name} buys {what} you brought home. {why}`,
			button = `See the offer: {Sheet.number(sale.total)} {sale.currency}`,
			action = { name = "shop", arg = `sell/{sale.trader}/{table.concat(sale.uids, ",")}` },
		}
	end
	return nil
end

local function card(sheet: Sheet.Sheet, it: Card, at: Column, y: number): number
	local s = at.s
	local x, w = at.x + 18 * s, at.w - 36 * s
	local lines = Look.lines(it.text, w, 23, s)
	local h = (66 + #lines * 30 + (if it.button then 80 else 10)) * s
	Look.surface(sheet, at.x, y, at.w, h)
	local under = Look.words(sheet, x, y + 12 * s, w, s, it.title, { size = 28, bold = true }) + 4 * s
	for _, line in lines do
		under = Look.words(sheet, x, under, w, s, line, { size = 23, colour = Look.dim })
	end
	if it.button then
		Look.button(sheet, x, y + h - 68 * s, w, 54 * s, s, {
			text = it.button,
			middle = true,
			action = it.action,
		})
	end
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
	if view and screen.whole ~= false then
		SquadLayout.names(sheet, view, screen, s)
	end
	local left: Column = { x = EDGE * s, y = 74 * s, w = LEFT * s, bottom = height - 56 * s, s = s }
	local right: Column =
		{ x = width - (EDGE + RIGHT) * s, y = 74 * s, w = RIGHT * s, bottom = height - 64 * s, s = s }
	home(sheet, view, screen, left)
	if screen.notice then
		Look.words(sheet, left.x, 216 * s, left.w, s, screen.notice, {
			colour = if screen.news then Look.text else Look.bad,
		})
	end
	local y = you(sheet, screen, right)
	if view then
		local it = advice(view, screen)
		y = if it then card(sheet, it, right, y) else y
		SquadLayout.invites(sheet, view, right.x, y, right.w, right.bottom, s)
	end
	return sheet
end

-- An invite, or else a line of news, over any other page: in the strip at the top, behind the tabs, or in
-- the one at the foot where the steps of going in fill the top.
function LobbyLayout.invite(
	view: View,
	width: number,
	height: number,
	steps: boolean?,
	notice: string?,
	fine: boolean?
): Sheet.Sheet
	local sheet: Sheet.Sheet = {}
	local s = Zoom.scale(width, height) -- the pages under it are as big as that too
	local w, h = 640 * s, (Look.NAV - 8) * s
	if steps then
		SquadLayout.invite(sheet, view, (width - w) / 2, height - (GoLayout.FOOT * s + h) / 2, w, h, s)
	else
		-- Behind the four traders, the longest there are. The money is under it for so long.
		local _, area = Page.start(width, height)
		local first = 1330 * s
		local wide = math.min(area.w - first, w)
		if #view.invites > 0 then
			SquadLayout.invite(sheet, view, area.x + first, 4 * s, wide, h, s)
		elseif notice then
			SquadLayout.news(sheet, notice, fine == true, area.x + first, 4 * s, wide, h, s)
		end
	end
	return sheet
end

return LobbyLayout
