--!strict
-- What you go into the raid with, in short, what is missing, and what can still be
-- done about it: insuring it and treating wounds.
local Belongings = require("../Economy/Belongings")
local Going = require("./Going")
local Injuries = require("../Health/Injuries")
local Insurance = require("../Economy/Insurance")
local Items = require("../Items")
local Look = require("../Menu/Look")
local LootRoll = require("../Inventory/LootRoll")
local Packed = require("./Packed")
local Page = require("../Menu/Page")
local Sheet = require("../Menu/Sheet")

type View = Going.View
type Screen = Going.Screen

local CarryLayout = {}

local GAP = 8

-- Something that can still be done before going: a line with a button.
type Offer = {
	text: string,
	note: string,
	colour: any,
	button: string,
	price: number?,
	action: string,
	arg: any?,
}
local function offer(
	sheet: Sheet.Sheet,
	area: Page.Area,
	screen: Screen,
	x: number,
	y: number,
	w: number,
	it: Offer
): number
	local s, px = area.s, area.px
	local h, button = px(78), px(196)
	Look.surface(sheet, x, y, w, h)
	local room = w - button - px(44)
	Look.words(sheet, x + px(18), y + px(9), room, s, it.text, { bold = true, colour = it.colour })
	Look.words(sheet, x + px(18), y + px(42), room, s, it.note, { size = Look.small, colour = Look.dim })
	local can = it.price == nil or screen.money ~= nil and screen.money >= it.price
	local bx, by, high = x + w - button - px(12), y + px(12), h - px(24)
	Look.button(sheet, bx, by, button, high, s, {
		text = it.button,
		note = if it.price then Sheet.number(it.price) else nil,
		middle = it.price == nil,
		noteSize = Look.body,
		noteColour = if can then Look.text else Look.bad,
		action = if can then { name = it.action, arg = it.arg } else nil,
	})
	return y + h + px(GAP)
end

-- What you have on, in short, and what is missing.
function CarryLayout.draw(
	sheet: Sheet.Sheet,
	area: Page.Area,
	view: View,
	screen: Screen,
	x: number,
	y: number,
	w: number,
	bottom: number
)
	local s, px = area.s, area.px
	if Going.drifts(view, screen) then
		y = Look.heading(sheet, x, y, w, s, "You carry", "borrowed")
		for _, line in
			Look.lines("You see it when you're in. If you get out, all of it is yours.", w, Look.body, s)
		do
			y = Look.words(sheet, x, y, w, s, line, { colour = Look.dim })
		end
		return
	end
	-- At the foot: where that can be changed. The pages lead back here.
	local half = (w - px(GAP)) // 2
	bottom -= px(54)
	for i, place in { { "Your gear", "stash" }, { "Gear sets", "sets" } } do
		Look.button(sheet, x + (i - 1) * (half + px(GAP)), bottom, half, px(54), s, {
			text = place[1],
			middle = true,
			action = { name = "go", arg = place[2] },
		})
	end
	bottom -= px(GAP)
	local person = screen.person
	if person == nil then
		Look.heading(sheet, x, y, w, s, "You carry", "Loading")
		return
	end
	local has = Packed.of(person)
	local worth = Packed.worth(person)
	y = Look.heading(
		sheet,
		x,
		y,
		w,
		s,
		"You carry",
		if worth > 0
			then `worth {Sheet.number(worth)} Marks`
			elseif #has.rows > 0 then "free start gear"
			else nil
	)
	for _, lack in has.lacks do
		if lack.bad then
			local h = px(62)
			table.insert(
				sheet,
				{ x = x, y = y, w = w, h = h, fill = Look.panel, fade = 0.05, line = Look.bad } :: Sheet.Element
			)
			Sheet.box(sheet, x, y, px(7), h, Look.bad)
			Page.word(sheet, x + px(24), y, w - px(40), h, s, lack.text, {
				size = 30,
				bold = true,
				colour = Look.bad,
			})
			y += h + px(GAP)
		end
	end
	local offers: { Offer } = {}
	for _, theirs in screen.theirs or {} do
		local roots: { Items.Item } = { person }
		if screen.stash then
			table.insert(roots, screen.stash)
		end
		local things = #Belongings.find(theirs, roots)
		if things > 0 then
			table.insert(offers, {
				text = `{theirs.name}'s gear: {if things == 1 then "1 thing" else `{things} things`}`,
				note = "You carried it out of the raid",
				colour = Look.text,
				button = "Give back",
				action = "giveBack",
				arg = theirs.owner,
			})
		end
	end
	local hurt = screen.injuries
	local state = if hurt then Injuries.now(hurt.state, screen.now, hurt.speed) else nil
	local wounds = if state then Injuries.words(state) else {}
	if hurt and state and #wounds > 0 then
		local more = if #wounds > 1 then ` and {#wounds - 1} more` else ""
		table.insert(offers, {
			text = `Not fit: {string.lower(wounds[1])}{more}`,
			note = `Heals in {math.ceil(Injuries.left(hurt.state, screen.now, hurt.speed) / 60)} min`,
			colour = Look.bad,
			button = "Treat",
			price = Injuries.price(state),
			action = "treat",
		})
	end
	local open, price = 0, 0 -- a gun with its parts is one thing
	for _, row in Insurance.rows(person, view.me) do
		open += row.open
		price += row.price
	end
	-- Nothing is lost on a practice raid.
	if open > 0 and not Going.practice(view, screen) then
		table.insert(offers, {
			text = if open == 1 then "1 thing isn't insured" else `{open} things aren't insured`,
			note = "What nobody takes comes back",
			colour = Look.text,
			button = "Insure",
			price = price,
			action = "insure",
		})
	end
	-- Each thing a line, as high as the rest leaves room for.
	local small = {}
	for _, lack in has.lacks do
		if not lack.bad then
			table.insert(small, lack)
		end
	end
	local room = bottom - y - #offers * px(78 + GAP) - #small * px(36)
	local h = math.clamp(room // math.max(1, #has.rows) - px(GAP), px(58), px(76))
	for _, row in has.rows do
		if y + h > bottom - #offers * px(78 + GAP) then
			break
		end
		Look.surface(sheet, x, y, w, h)
		local def = if row.item then Items.get(row.item) else nil
		local wide = px(104)
		if row.item and def then
			Look.tile(sheet, x + px(6), y + px(5), wide, h - px(10), s, {
				picture = row.item,
				gun = row.look,
				sort = LootRoll.sort(def),
				name = "",
			})
		end
		local from = x + wide + px(20)
		local names = x + w - px(12) - from
		local size = math.min(Look.body, Look.body * names / math.max(1, Look.width(row.name, Look.body, s)))
		local under = y + (h - px(56)) // 2
		Look.words(sheet, from, under, names, s, row.name, { size = size, bold = true })
		Look.words(sheet, from, under + px(29), names, s, row.value, {
			size = 22,
			colour = if row.value == "No magazine" then Look.bad else Look.dim,
		})
		y += h + px(GAP)
	end
	for _, lack in small do
		Sheet.box(sheet, x, y + px(4), px(5), px(24), Look.amber)
		Look.words(sheet, x + px(20), y, w - px(20), s, lack.text, { colour = Look.amber })
		y += px(36)
	end
	y += px(4)
	for _, each in offers do
		if y + px(78) <= bottom + px(GAP) then
			y = offer(sheet, area, screen, x, y, w, each)
		end
	end
end

return CarryLayout
