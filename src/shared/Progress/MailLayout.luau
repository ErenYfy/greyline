--!strict
-- The messages page: who wrote on the left, what they wrote in the middle with the
-- newest at the bottom, and on the right who that is. Finds the words for a letter
-- (Progress/Mail only keeps what it is about).
local Deals = require("../Traders/Deals")
local Features = require("../Features")
local Items = require("../Items")
local Look = require("../Menu/Look")
local Mail = require("./Mail")
local Page = require("../Menu/Page")
local LootRoll = require("../Inventory/LootRoll")
local Parcels = require("../Economy/Parcels")
local People = require("../Traders/People")
local PeopleLayout = require("../Traders/PeopleLayout")
local Quests = require("./Quests")
local Sheet = require("../Menu/Sheet")
local Traders = require("../Traders")

export type Box = { x: number, y: number, w: number, h: number }
export type View = {
	width: number,
	height: number,
	unix: number,
	list: { Mail.Letter }, -- the oldest first
	read: { [string]: number },
	seen: number, -- the last one that was read when this page was opened
	from: string?, -- whose are open
	up: number, -- pixels above the newest
	parcels: { Parcels.Parcel },
	progress: Quests.Progress?,
	traders: { [string]: Deals.Record },
	help: number?, -- what the hideout adds to the Marks of a quest
	marks: number?,
	notes: { [string]: string }?,
	news: { string }?,
}
export type Out = { sheet: Sheet.Sheet, list: Box, most: number }

local MailLayout = {}

local WHO, CARD, GAP = 440, 380, 32
local ROW = 92
local PAD, LINE, TILE = 22, 32, 92
local BETWEEN = 12
local SLIM = 18 -- for the bar beside the letters
local FACE, INSIDE = 64, 16 -- the picture beside a letter, and the edge around all of them
local GOODS, NEXT = 5, 3 -- pictures of what somebody sells: in a letter, and of their next level

type Sender = { name: string, role: string, line: string, picture: string }
local OTHERS: { [string]: Sender } = {
	insurance = {
		name = "Insurance",
		role = "Lost gear on its way back",
		line = "What nobody else carries out comes back to you.",
		picture = "carrier_strake_op6",
	},
	market = {
		name = "Market",
		role = "What you sold and bought",
		line = "The Marks go straight into your stash.",
		picture = "marks",
	},
	drifter = {
		name = "Your drifter",
		role = "What came back from a drifter run",
		line = "It was theirs, now it's yours.",
		picture = "pack_assault",
	},
	stash = {
		name = "Storage",
		role = "What had no room in your stash",
		line = "It waits here until you make room.",
		picture = "case_items",
	},
}

-- What each of them says besides the quest itself. `first` instead of `hello` while
-- nobody has quests.
local SAYS: { [string]: { hello: string, first: string, work: { string }, thanks: { string }, shelf: { string } } } =
	{
		quartermaster = {
			hello = "So you're the new one. I sign for the guns here, and I don't sell to people I don't know. Do something for me first.",
			first = "So you're the new one. I sign for the guns here. The good ones stay on the back shelf until I know you: come home alive a few times, and trade with me.",
			work = {
				"I have something for you.",
				"Orders are up. Read them before you go in.",
				"Need somebody who comes back.",
			},
			thanks = {
				"Good. That's how it's done.",
				"Signed and filed. Your pay is in your stash.",
				"I'll remember that.",
				"You came back with all your fingers. I like that.",
				"The others said it couldn't be done. I didn't ask them again.",
			},
			shelf = { "You've earned a look at the back shelf.", "I opened another crate for you." },
		},
		ilse = {
			hello = "I patch up whoever makes it back. Try to make it back. And if you pass something I can use, bring it.",
			first = "I patch up whoever makes it back. Try to make it back. If you find medicine you don't need, I pay for it.",
			work = {
				"I could use a pair of hands.",
				"If you're going in anyway, listen.",
				"Somebody has to do it, and I can't leave.",
			},
			thanks = {
				"Thank you. Now sit down and drink something.",
				"That helps more than you know.",
				"You're not even bleeding. Well done.",
				"I wrote your name down. On the good list.",
				"Someone sleeps better tonight because of you.",
			},
			shelf = {
				"I kept some better things aside for you.",
				"You may look into the locked cabinet now.",
			},
		},
		tinker = {
			hello = "You there. Do you throw things away? Don't. Bring them to me and I'll make something of them.",
			first = "You there. Do you throw things away? Don't. I buy tools and gun parts, and I repair what you broke.",
			work = {
				"I'm building something and a piece is missing.",
				"Got a minute? It's a small thing. Mostly.",
				"This one is interesting, I promise.",
			},
			thanks = {
				"Ha! It fits. Take this.",
				"Beautiful. Don't touch it, it's warm.",
				"I knew you'd find it.",
				"Look at that. It hums!",
				"You have good eyes. Keep them.",
			},
			shelf = {
				"I put the good parts on the table for you.",
				"There's a drawer I don't show everybody.",
			},
		},
		broker = {
			hello = "We haven't met, and we aren't meeting now. But I pay well for small favors.",
			first = "We haven't met, and we aren't meeting now. But if you find something shiny, I pay more than the others.",
			work = {
				"There is a small matter.",
				"Someone is asking for something. I thought of you.",
				"Discreetly, if you can.",
			},
			thanks = {
				"A pleasure. This never happened.",
				"My client is pleased.",
				"Prompt. I like that.",
				"Consider the debt paid. Mine, not yours.",
				"You ask no questions. That is worth something.",
			},
			shelf = { "Certain things are available to you now.", "My other list is open to you." },
		},
	}

local traders: { [string]: People.Trader } = {}
for _, trader in People.list do
	traders[trader.id] = trader
end

function MailLayout.sender(from: string): Sender
	local trader = traders[from]
	return if trader
		then { name = trader.name, role = trader.role, line = trader.line, picture = `trader_{trader.id}` }
		else OTHERS[from] or OTHERS.stash
end

local function named(thing: Mail.Thing): string
	local def = Items.get(thing.id)
	return if def then def.name else thing.id
end

local order: { [string]: number } = {}
for i, quest in Quests.list do
	order[quest.id] = i
end

-- One of the things they say: the same each time it's opened, and another for the
-- next quest.
local function pick(list: { string }, letter: Mail.Letter): string
	local first = if letter.ids then order[letter.ids[1]] else nil
	return list[(first or letter.count or letter.n) % #list + 1]
end

-- A letter's name and what it says.
function MailLayout.words(letter: Mail.Letter): (string, string)
	local says = SAYS[letter.from]
	local quest = if letter.ids then Quests.get(letter.ids[1]) else nil
	if letter.kind == "hello" and says then
		return "Hello", if Features.quests then says.hello else says.first
	elseif letter.kind == "work" and says then
		local said = if quest and #(letter.ids :: { string }) == 1
			then ` {table.concat(quest.text, " ")}`
			else ""
		return "New work", pick(says.work, letter) .. said
	elseif letter.kind == "thanks" and says then
		return if quest then quest.name else "Done",
			if quest and quest.thanks then quest.thanks else pick(says.thanks, letter)
	elseif letter.kind == "shelf" and says then
		return `{if Features.quests then "Trust level" else "Level"} {letter.count or 1}`,
			pick(says.shelf, letter)
	elseif letter.kind == "taken" then
		local count = letter.count or 1
		return "Not coming back",
			if count == 1
				then "Somebody else carried one of your insured things out of the raid."
				else `Somebody else carried {count} of your insured things out of the raid.`
	elseif letter.kind == "sold" then
		local thing = if letter.things then letter.things[1] else nil
		return "Sold",
			`Your {if thing then named(thing) else "offer"} was bought for {Sheet.number(letter.count or 0)} Marks.`
	elseif letter.from == "insurance" then
		return "Your insured gear", "This is what you lost in the raid. We are getting it back for you."
	elseif letter.from == "drifter" then
		return "A drifter came back", "Everything they carried out is yours."
	elseif letter.from == "market" then
		return "No room in your stash", "Your stash was full, so this waits here."
	end
	return "No room in your stash",
		"This didn't fit any more. Nothing is lost, make some room and collect it."
end

-- What it's about in one line, for the list of who wrote.
local function brief(letter: Mail.Letter): string
	local title = MailLayout.words(letter)
	local first = letter.ids and Quests.get(letter.ids[1])
	if letter.kind == "work" and first then
		local many = #(letter.ids :: { string })
		return if many > 1 then `{many} new quests` else `New quest: {first.name}`
	elseif letter.kind == "thanks" then
		return `Done: {title}`
	elseif letter.kind == "sold" and letter.things and letter.things[1] then
		return `{title}: {named(letter.things[1])}`
	end
	return title
end

function MailLayout.ago(seconds: number): string
	return if seconds < 90
		then "Just now"
		elseif seconds < 3600 then `{seconds // 60} min ago`
		elseif seconds < 86400 then `{seconds // 3600} h ago`
		elseif seconds < 2 * 86400 then "Yesterday"
		else `{seconds // 86400} days ago`
end

-- Who wrote, the newest first.
function MailLayout.senders(list: { Mail.Letter }): { Mail.Letter }
	local newest: { [string]: Mail.Letter } = {}
	for _, letter in list do
		newest[letter.from] = letter
	end
	local order: { Mail.Letter } = {}
	for _, letter in newest do
		table.insert(order, letter)
	end
	table.sort(order, function(a: Mail.Letter, b: Mail.Letter): boolean
		return a.n > b.n
	end)
	return order
end

local function face(sheet: Sheet.Sheet, x: number, y: number, size: number, picture: string, pad: number?)
	table.insert(sheet, { x = x, y = y, w = size, h = size, fill = Look.cell, line = Look.line } :: any)
	local trader = string.sub(picture, 1, 7) == "trader_"
	table.insert(
		sheet,
		{
			x = x + 1,
			y = y + 1,
			w = size - 2,
			h = size - 2,
			picture = picture,
			pad = if trader then nil else pad or 0.14,
		} :: any
	)
end

local function people(sheet: Sheet.Sheet, area: Page.Area, view: View, order: { Mail.Letter }, from: string?)
	local s, px = area.s, area.px
	local w = px(WHO)
	local y = Look.heading(sheet, area.x, area.y, w, s, "Who wrote")
	for _, letter in order do
		local h = px(ROW)
		if y + h > area.bottom then
			break
		end
		local who, on = MailLayout.sender(letter.from), letter.from == from
		local new = Mail.unread(view, letter.from)
		Look.choice(sheet, area.x, y, w, h - px(6), s, on, { name = "who", arg = letter.from })
		local size = h - px(22)
		face(sheet, area.x + px(16), y + px(8), size, who.picture)
		local left = area.x + px(30) + size
		local room = area.x + w - px(16) - left
		Look.words(sheet, left, y + px(12), room - px(110), s, who.name, { bold = true })
		Look.words(sheet, left, y + px(15), room, s, MailLayout.ago(view.unix - letter.at), {
			size = Look.small,
			colour = if new > 0 then Look.amber else Look.dim,
			align = "right",
		})
		Page.fit(sheet, left, y + px(44), room - px(44), px(32), s, brief(letter), {
			size = Look.small,
			colour = if new > 0 then Look.text else Look.dim,
		})
		if new > 0 then
			local across = px(28)
			table.insert(
				sheet,
				{
					x = area.x + w - px(16) - across,
					y = y + px(46),
					w = across,
					h = across,
					round = across / 2,
					fill = Look.amber,
					text = tostring(new),
					look = true,
					flat = true,
					bold = true,
					size = 20 * s,
					colour = Look.ink,
					align = "middle",
				} :: any
			)
		end
		y += h
	end
end

type Draw = (sheet: Sheet.Sheet, x: number, y: number) -> ()

-- One letter, drawn from the top at `y`. Returns where it ends.
local function letterAt(
	sheet: Sheet.Sheet,
	area: Page.Area,
	view: View,
	x: number,
	y: number,
	w: number,
	letter: Mail.Letter
): number
	local s, px = area.s, area.px
	local side = px(FACE)
	face(sheet, x, y, side, MailLayout.sender(letter.from).picture)
	x, w = x + side + px(12), w - side - px(12)
	local surface = #sheet + 1
	Look.surface(sheet, x, y, w, 0)
	if letter.n > view.seen then
		Sheet.box(sheet, x, y, px(5), 0, Look.amber)
	end
	local top, left, room = y, x + px(PAD), w - px(PAD) * 2
	local title, text = MailLayout.words(letter)
	y += px(14)
	Look.words(sheet, left, y, room - px(180), s, title, { bold = true })
	Look.words(sheet, left, y + px(3), room, s, MailLayout.ago(view.unix - letter.at), {
		size = Look.small,
		colour = Look.dim,
		align = "right",
	})
	y += px(38)
	for _, line in Look.lines(text, room, Look.body, s) do
		Look.words(sheet, left, y, room, s, line)
		y += px(LINE)
	end
	y += px(6)

	local quest = if letter.ids then Quests.get(letter.ids[1]) else nil
	local things: { Mail.Thing } = letter.things or {}
	local parcel: Parcels.Parcel? = nil
	if letter.kind == "thanks" and quest then
		things = {}
		local marks = Quests.marks(quest, view.help)
		if marks > 0 then
			table.insert(things, { id = "marks", count = marks })
		end
		for _, each in quest.reward.items or {} do
			table.insert(things, { id = each.id, count = each.count })
		end
	elseif letter.kind == "shelf" or (letter.kind == "hello" and not Features.quests) then
		-- What they talk about, to look at.
		local goods: { string } = if traders[letter.from]
			then PeopleLayout.from(letter.from, letter.count or 1)
			else {}
		things = {}
		for i = 1, math.min(GOODS, #goods) do
			table.insert(things, { id = goods[i] })
		end
	elseif letter.parcel then
		for _, one in view.parcels do
			parcel = if one.id == letter.parcel then one else parcel
		end
	elseif Features.quests and (letter.kind == "work" or letter.kind == "hello") and letter.ids then
		for i, id in letter.ids do
			local offered = Quests.get(id)
			if offered == nil then
				continue
			end
			local status = if view.progress then Quests.status(view.progress, offered) else "locked"
			local h = px(50)
			Look.choice(sheet, left, y, room, h, s, false, { name = "quest", arg = id })
			Page.fit(sheet, left + px(16), y, px(330), h, s, offered.name, { bold = true })
			local more = #offered.tasks - 1
			local task = Quests.words(offered.tasks[1]) .. (if more > 0 then `, and {more} more` else "")
			Page.fit(sheet, left + px(362), y, room - px(362 + 130), h, s, task, {
				size = Look.small,
				colour = Look.dim,
			})
			Page.word(
				sheet,
				left + room - px(116),
				y,
				px(100),
				h,
				s,
				if status == "open"
					then "New"
					elseif status == "done" then "Done"
					elseif status == "ready" then "Reward"
					elseif status == "active" then "Taken"
					else "Locked",
				{
					size = Look.small,
					colour = if status == "open" or status == "ready" then Look.amber else Look.dim,
					align = "right",
				}
			)
			y += h + px(6)
			if i == #letter.ids then
				y += px(4)
			end
		end
	end
	if #things > 0 then
		local size, space = px(TILE), px(6)
		local at, last = left, left + room - px(210)
		for i, thing in things do
			local def = Items.get(thing.id)
			local w = if def and def.gun then size * 2 else size -- a gun is long
			local over = #things - i + 1 + (letter.more or 0)
			if at + w > last or (over > 1 and at + w + space + size > last) then
				Look.surface(sheet, at, y, size, size)
				Page.word(sheet, at, y, size, size, s, `+ {over}`, { colour = Look.dim, align = "middle" })
				break
			end
			local count = thing.count or 1
			local note = if count > 1 then Sheet.number(count) else nil
			Page.thing(sheet, area, at, y, w, size, thing.id, note, thing.gun)
			Look.lookup(sheet, at, y, w, size, thing.id)
			at += w + space
		end
		local right, wide = left + room, px(196)
		if letter.parcel then
			local here = parcel ~= nil and view.unix >= parcel.at
			local gone = parcel == nil and letter.till ~= nil and view.unix >= letter.till
			if parcel and here then
				Look.button(sheet, right - wide, y, wide, px(52), s, {
					text = "Collect",
					middle = true,
					main = true,
					action = { name = "collect", arg = parcel.id },
				})
				Look.words(
					sheet,
					right - wide,
					y + px(60),
					wide,
					s,
					`{Page.time(parcel.till - view.unix)} left`,
					{
						size = Look.small,
						colour = Look.dim,
						align = "right",
					}
				)
			else
				Look.words(
					sheet,
					right - wide,
					y + px(4),
					wide,
					s,
					if parcel then "On its way" elseif gone then "Not collected" else "Collected",
					{ align = "right", bold = parcel ~= nil, colour = if parcel then Look.text else Look.dim }
				)
				if parcel then
					Look.words(
						sheet,
						right - wide,
						y + px(36),
						wide,
						s,
						`Here in {Page.time(parcel.at - view.unix)}`,
						{
							size = Look.small,
							colour = Look.dim,
							align = "right",
						}
					)
				end
			end
		elseif letter.kind == "shelf" then
			Look.button(sheet, right - wide, y, wide, px(52), s, {
				text = "See what's new",
				middle = true,
				action = { name = "shop", arg = `{letter.from}/` },
			})
		elseif letter.kind == "thanks" and quest then
			Look.words(
				sheet,
				right - wide,
				y + px(4),
				wide,
				s,
				`+{Sheet.number(quest.reward.xp)} experience`,
				{
					size = Look.small,
					align = "right",
				}
			)
			Look.words(sheet, right - wide, y + px(34), wide, s, `+{quest.reward.trust} trust`, {
				size = Look.small,
				align = "right",
			})
		end
		y += size + px(4)
	end
	y += px(12)
	sheet[surface].h = y - top
	if letter.n > view.seen then
		sheet[surface + 1].h = y - top
	end
	return math.max(y, top + side)
end

-- What their next level takes and brings, as far as there is room.
local function ahead(
	sheet: Sheet.Sheet,
	area: Page.Area,
	view: View,
	trader: People.Trader,
	level: number,
	x: number,
	y: number,
	w: number,
	bottom: number
)
	local s, px = area.s, area.px
	for _, need in PeopleLayout.needs(trader, view.traders[trader.id], view.progress) do
		if y + px(50) > bottom then
			return
		end
		local met = need.have >= need.need
		local value = `{Sheet.number(math.floor(need.have))} / {Sheet.number(need.need)}`
		Look.meter(
			sheet,
			x,
			y,
			w,
			s,
			need.name,
			if met then "Done" else value,
			need.have / need.need,
			if met then Look.good else Look.bone
		)
		y += px(50)
	end
	local later = PeopleLayout.from(trader.id, level + 1)
	local small: Look.Words = { size = Look.small, colour = Look.dim }
	local high = px(76)
	if #later > 0 and y + px(34) + high <= bottom then
		Look.words(sheet, x, y, w, s, `From level {level + 1}`, small)
		local each = (w - px(6) * (NEXT - 1)) // NEXT
		for i = 1, math.min(NEXT, #later) do
			local def = assert(Items.get(later[i]))
			local left = x + (i - 1) * (each + px(6))
			Look.tile(sheet, left, y + px(34), each, high, s, {
				picture = def.id,
				sort = LootRoll.sort(def),
				name = def.short or def.name,
			})
			Look.lookup(sheet, left, y + px(34), each, high, def.id)
		end
		y += px(34 + 16) + high
	end
	if y + px(28) <= bottom then
		local _, wait = Traders.restock(trader.id, view.unix)
		Look.words(sheet, x, y, w, s, `New goods in {Page.time(wait)}`, small)
	end
end

local function card(sheet: Sheet.Sheet, area: Page.Area, view: View, from: string)
	local s, px = area.s, area.px
	local w = px(CARD)
	local x, y = area.x + area.w - w, area.y
	local who, trader = MailLayout.sender(from), traders[from]
	if trader then
		face(sheet, x, y, w, who.picture)
		y += w + px(16)
	else
		local h = px(220)
		Look.surface(sheet, x, y, w, h)
		table.insert(sheet, { x = x, y = y, w = w, h = h, picture = who.picture, pad = 0.2 } :: any)
		y += h + px(16)
	end
	Look.words(sheet, x, y, w, s, who.name, { size = 34, bold = true })
	y += px(44)
	Look.words(sheet, x, y, w, s, who.role, { size = Look.small, colour = Look.dim })
	y += px(40)
	for _, line in Look.lines(who.line, w, Look.body, s) do
		Look.words(sheet, x, y, w, s, line)
		y += px(LINE)
	end
	y += px(20)
	local function fact(name: string, value: string)
		Sheet.box(sheet, x, y + px(38), w, 1, Look.line, 0.4)
		Page.word(sheet, x, y, w, px(38), s, name, { size = Look.small, colour = Look.dim })
		Page.word(sheet, x, y, w, px(38), s, value, { size = Look.small, bold = true, align = "right" })
		y += px(42)
	end
	local h, foot = px(56), area.bottom - px(56)
	if trader then
		local progress = view.progress
		local level = Deals.level(view.traders[from], progress, from)
		fact(if Features.quests then "Trust level" else "Level", tostring(level))
		if progress and Features.quests then
			local done, all, running = 0, 0, 0
			for _, quest in Quests.offered(from :: any) do
				local status = Quests.status(progress, quest)
				all += 1
				done += if status == "done" then 1 else 0
				running += if status == "active" or status == "ready" then 1 else 0
			end
			fact("Quests done", `{done} of {all}`)
			fact("Quests running", tostring(running))
		end
		ahead(sheet, area, view, trader, level, x, y + px(10), w, foot - px(20))
		local half = if Features.quests then (w - px(10)) // 2 else w
		Look.button(sheet, x, foot, half, h, s, {
			text = "Trade",
			middle = true,
			action = { name = "shop", arg = `{from}/` },
		})
		if not Features.quests then
			return
		end
		Look.button(sheet, x + w - half, foot, half, h, s, {
			text = "Quests",
			middle = true,
			action = { name = "quest", arg = from },
		})
	else
		Look.button(sheet, x, foot, w, h, s, {
			text = if from == "market" then "To the market" else "Everything on its way",
			middle = true,
			action = { name = "go", arg = if from == "market" then "market" else "insurance" },
		})
	end
end

function MailLayout.solve(view: View): Out
	local sheet, area = Page.start(view.width, view.height, nil, Page.VEIL)
	local s, px = area.s, area.px
	local order = MailLayout.senders(view.list)
	local from = view.from or (order[1] and order[1].from)
	local x = area.x + px(WHO + GAP)
	local w = area.x + area.w - px(CARD + GAP) - x
	local list = { x = x, y = area.y, w = w, h = area.bottom - area.y }
	local most = 0
	if from == nil then
		Look.words(sheet, area.x, area.y, area.w, s, "Nobody has written to you yet", { colour = Look.dim })
	else
		people(sheet, area, view, order, from)
		-- One place for all they wrote, also while that is little.
		local edge = px(INSIDE)
		Sheet.box(sheet, x, list.y, w, list.h, Look.panel, 0.45)
		sheet[#sheet].line = Look.line
		x, w = x + edge, w - edge * 2
		list = { x = x, y = list.y + edge, w = w, h = list.h - edge * 2 }
		card(sheet, area, view, from)
		-- Worked out from the top, and then moved so that the newest is at the bottom.
		local letters: Sheet.Sheet, y = {}, 0
		for _, letter in view.list do
			if letter.from == from then
				y = letterAt(letters, area, view, x, y, w - px(SLIM), letter) + px(BETWEEN)
			end
		end
		y -= px(BETWEEN)
		most = math.max(0, y - list.h)
		local up = math.clamp(view.up, 0, most)
		local down = list.y - (most - up)
		local first = #sheet + 1
		for _, element in letters do
			element.y += down
			if element.y < list.y + list.h and element.y + element.h > list.y then
				table.insert(sheet, element)
			end
		end
		Sheet.cut(sheet, first, list.y, list.y + list.h)
		Look.scroll(sheet, x + w - px(6), list.y, list.h, s, y, most - up)
	end
	Page.finish(sheet, view.width, view.height, {
		page = "messages",
		title = "Messages",
		marks = view.marks,
		notes = view.notes,
		news = view.news,
	})
	return { sheet = sheet, list = list, most = most }
end

return MailLayout
