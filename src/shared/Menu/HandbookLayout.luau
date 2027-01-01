--!strict
-- The handbook: the shelves on the left, everything on the open one in the
-- middle, and on the right all there is to know about one thing.
local Collection = require("../Progress/Collection")
local Facts = require("../Items/Facts")
local Handbook = require("./Handbook")
local Hideout = require("../Hideout")
local InspectLayout = require("./InspectLayout")
local Items = require("../Items")
local LootRoll = require("../Inventory/LootRoll")
local Lately = require("../Economy/Lately")
local Look = require("./Look")
local Market = require("../Economy/Market")
local Page = require("./Page")
local Quests = require("../Progress/Quests")
local Sheet = require("./Sheet")
local Shown = require("../Inventory/Shown")
local Types = require("../Items/Types")

type Item = Types.Item
export type Box = { x: number, y: number, w: number, h: number }
export type View = {
	width: number,
	height: number,
	shelf: number,
	group: number?, -- nil shows all of the shelf
	item: Item?, -- the one that is looked at, as it comes from a shop
	scroll: number, -- pixels
	solid: boolean, -- the thing itself stands in its window
	wanted: boolean, -- it is on your own list
	marked: (Item) -> (boolean, boolean), -- for a quest, for the hideout or your list
	have: number,
	brought: Collection.State?, -- out of raids; nil without the collection
	progress: Quests.Progress?,
	home: Hideout.State?,
	lately: Lately.Seen?, -- what players paid for it
	money: number?,
	notes: { [string]: string }?,
	keys: boolean, -- there is a mouse
}
-- `list` is where the wheel scrolls, `most` how far, `at` how far down in it the
-- thing is that is looked at.
export type Out = { sheet: Sheet.Sheet, stage: Box, list: Box, most: number, at: number? }

local HandbookLayout = {}

local TREE, CARD, GAP = 320, 580, 32
local SHELF, GROUP = 44, 33
local HEAD, BETWEEN = 38, 16 -- over the things of one group, and before the next one
local TILE, TALL, SPACE = 132, 0.84, 6
local GUN, GUN_TALL = 222, 0.5 -- a gun is long
local STAGE, ROW, LINE = 246, 30, 36
local FITS, LOW = 6, 0.8 -- tiles next to each other of what goes with it
local SLIM = 16 -- for the bar beside the list

-- How many things stand there, and how many of them they have brought out.
local function counted(view: View, groups: { Handbook.Group }): string
	local have, all, things = 0, 0, 0
	for _, group in groups do
		things += #group.items
		if view.brought then
			local mine, most = Collection.of(view.brought, group.items)
			have, all = have + mine, all + most
		end
	end
	return if all > 0 then `{have} of {all}` else tostring(things)
end

local function tree(sheet: Sheet.Sheet, area: Page.Area, view: View)
	local s, px = area.s, area.px
	local x, y, w = area.x, area.y, px(TREE)
	for i, shelf in Handbook.shelves() do
		local open = i == view.shelf
		Look.choice(sheet, x, y, w, px(SHELF), s, open and view.group == nil, { name = "shelf", arg = i })
		Page.word(sheet, x + px(20), y, w - px(130), px(SHELF), s, shelf.name, { bold = open })
		Page.word(sheet, x + w - px(120), y, px(104), px(SHELF), s, counted(view, shelf.groups), {
			size = Look.small,
			colour = Look.dim,
			align = "right",
		})
		y += px(SHELF) + px(4)
		if not open or #shelf.groups < 2 then
			continue
		end
		for j, group in shelf.groups do
			local on = j == view.group
			table.insert(
				sheet,
				{
					x = x + px(20),
					y = y,
					w = w - px(20),
					h = px(GROUP),
					fill = if on then Look.line else Look.cell,
					fade = if on then 0.25 else 1,
					over = if on then nil else Look.cell,
					action = { name = "group", arg = if on then nil else j },
				} :: Sheet.Element
			)
			Page.fit(sheet, x + px(34), y, w - px(140), px(GROUP), s, group.name, {
				size = Look.small,
				bold = on,
				colour = if on then Look.text else Look.dim,
			})
			Page.word(sheet, x + w - px(106), y, px(90), px(GROUP), s, counted(view, { group }), {
				size = Look.small,
				colour = Look.dim,
				align = "right",
			})
			y += px(GROUP)
		end
		y += px(8)
	end
end

-- Everything on the open shelf. Returns how high all of it is, and where in it
-- the chosen thing is.
local function things(sheet: Sheet.Sheet, area: Page.Area, view: View, at: Box): (number, number?)
	local s, px = area.s, area.px
	local shelf = Handbook.shelves()[view.shelf]
	local inner = at.w - px(SLIM)
	local gun = shelf.id == "gun"
	local space = px(SPACE)
	local columns = math.max(1, (inner + space) // (px(if gun then GUN else TILE) + space))
	local w = (inner + space) // columns - space
	local h = math.floor(w * (if gun then GUN_TALL else TALL))
	local y = at.y - view.scroll
	local first = #sheet + 1
	local found: number? = nil
	for j, group in shelf.groups do
		if view.group and view.group ~= j then
			continue
		end
		if y > at.y - view.scroll then
			y += px(BETWEEN)
		end
		if y + px(HEAD) > at.y and y < at.y + at.h then
			Look.words(sheet, at.x, y, inner - px(110), s, group.name, { size = 26, bold = true })
			Look.words(sheet, at.x + inner - px(110), y + px(4), px(110), s, counted(view, { group }), {
				size = Look.small,
				colour = Look.dim,
				align = "right",
			})
		end
		y += px(HEAD)
		for i, def in group.items do
			local top = y + (i - 1) // columns * (h + space)
			local on = view.item ~= nil and view.item.id == def.id
			if on then
				found = top - (at.y - view.scroll)
			end
			if top + h <= at.y or top >= at.y + at.h then
				continue -- there are hundreds of gun parts
			end
			local x = at.x + (i - 1) % columns * (w + space)
			local needed, wanted = view.marked({ uid = "book", id = def.id, found = true })
			Look.tile(sheet, x, top, w, h, s, {
				picture = def.id,
				gun = Shown.new(def.id),
				sort = LootRoll.sort(def),
				name = def.short,
				apart = true,
				found = view.brought ~= nil and view.brought[def.id] == true,
				needed = needed,
				wanted = wanted,
			})
			table.insert(
				sheet,
				{
					x = x + 1,
					y = top + 1,
					w = w - 1,
					h = h - 1,
					line = if on then Look.bone else nil,
					over = if on then nil else Look.bone,
					fade = Look.GLOW,
					action = { name = "item", arg = def.id },
				} :: any
			)
		end
		y += math.ceil(#group.items / columns) * (h + space) - space
	end
	Sheet.cut(sheet, first, at.y, at.y + at.h)
	local all = y - (at.y - view.scroll)
	Look.scroll(sheet, at.x + at.w - px(6), at.y, at.h, s, all, view.scroll)
	return all, found
end

-- A heading and as many of the lines as have room. Returns where it ends.
local function lines(
	sheet: Sheet.Sheet,
	area: Page.Area,
	x: number,
	y: number,
	w: number,
	name: string,
	list: { Handbook.Line },
	most: number,
	none: string?
): number
	local s, px = area.s, area.px
	Look.heading(sheet, x, y, w, s, name)
	y += px(40)
	if #list == 0 and none then
		Look.words(sheet, x, y + px(4), w, s, none, { size = Look.small, colour = Look.dim })
		return y + px(LINE)
	end
	local shown = if #list > most then most - 1 else #list
	for i = 1, shown do
		local line = list[i]
		local h, left = px(LINE), x + px(10)
		Page.row(sheet, x, y, w, h, i % 2 == 1)
		local to = line.shop or line.offers
		if to then
			table.insert(
				sheet,
				{
					x = x,
					y = y,
					w = w,
					h = h - 1,
					over = Look.line,
					action = { name = if line.shop then "shop" else "offers", arg = to },
				} :: any
			)
		end
		if line.face then
			local size = h - px(6)
			table.insert(
				sheet,
				{
					x = left,
					y = y + px(3),
					w = size,
					h = size,
					picture = line.face,
					fade = if line.state == "done" then 0.5 else nil,
				} :: any
			)
			left += size + px(10)
		end
		local more = if line.state == "done" then "Done" else line.more or ""
		local wide = math.min(px(250), math.ceil(Look.width(more, Look.small, s)))
		Page.fit(sheet, x + w - px(10) - wide, y, wide, h, s, more, {
			size = Look.small,
			align = "right",
			colour = if line.state == "done" then Look.dim else Look.text,
		})
		Page.fit(sheet, left, y, x + w - px(26) - wide - left, h, s, line.text, {
			size = Look.small,
			colour = if line.state == "done"
				then Look.dim
				elseif line.state == "now" then Look.amber
				else Look.text,
		})
		y += h
	end
	if #list > shown then
		Look.words(sheet, x + px(10), y + px(5), w, s, `And {#list - shown} more`, {
			size = Look.small,
			colour = Look.dim,
		})
		y += px(LINE)
	end
	return y
end

-- What goes together with it, in as many rows as there is room for.
local function fits(sheet: Sheet.Sheet, area: Page.Area, at: Box, name: string, list: { string })
	local s, px = area.s, area.px
	local space = px(SPACE)
	local w = (at.w + space) // FITS - space
	local h = math.floor(w * LOW)
	Look.heading(sheet, at.x, at.y, at.w, s, name)
	Look.words(sheet, at.x, at.y + px(4), at.w, s, tostring(#list), {
		size = Look.small,
		colour = Look.dim,
		align = "right",
	})
	local top = at.y + px(40)
	local rows = math.max(1, (at.h - px(40) + space) // (h + space))
	for i = 1, math.min(#list, rows * FITS) do
		local def = Items.get(list[i]) :: Types.Def
		local x, y = at.x + (i - 1) % FITS * (w + space), top + (i - 1) // FITS * (h + space)
		if i == rows * FITS and #list > i then
			Look.surface(sheet, x, y, w, h)
			Page.word(sheet, x, y, w, h, s, `+ {#list - i + 1}`, { colour = Look.dim, align = "middle" })
			return
		end
		Look.tile(sheet, x, y, w, h, s, {
			picture = def.id,
			gun = Shown.new(def.id),
			sort = LootRoll.sort(def),
			name = def.short,
			apart = true,
		})
		table.insert(
			sheet,
			{
				x = x + 1,
				y = y + 1,
				w = w - 1,
				h = h - 1,
				over = Look.bone,
				fade = Look.GLOW,
				action = { name = "item", arg = def.id },
			} :: any
		)
	end
end

local function card(sheet: Sheet.Sheet, area: Page.Area, view: View, at: Box): Box
	local s, px = area.s, area.px
	local item = view.item :: Item
	local shelf = Handbook.shelves()[view.shelf]
	local def: Types.Def? = nil
	local kind = shelf.name
	for _, group in shelf.groups do
		for _, each in group.items do
			if each.id == item.id then
				def, kind = each, if #shelf.groups > 1 then `{shelf.name}, {group.name}` else shelf.name
			end
		end
	end
	local x, y, w = at.x, at.y, at.w
	local name = if def then def.name else ""
	Page.fit(sheet, x, y, w, px(36), s, name, { size = 32, bold = true })
	y += px(38)
	Look.words(sheet, x, y, w, s, kind, { size = Look.small, colour = Look.dim })
	if view.have > 0 then
		Look.words(sheet, x, y, w, s, `You have {Sheet.number(view.have)}`, {
			size = Look.small,
			align = "right",
		})
	end
	y += px(32)
	local stage = { x = x, y = y, w = w, h = px(STAGE) }
	Look.surface(sheet, x, y, w, stage.h)
	table.insert(
		sheet,
		{
			x = x + w // 2 - px(250),
			y = y + stage.h // 2 - px(130),
			w = px(500),
			h = px(260),
			soft = true,
			fill = Look.line,
			fade = 0.55,
			cut = { y, y + stage.h },
		} :: any
	)
	if not view.solid then
		table.insert(
			sheet,
			{
				x = x,
				y = y,
				w = w,
				h = stage.h - px(26),
				picture = item.id,
				gun = Shown.new(item.id),
				pad = 0.1,
			} :: any
		)
	end
	Look.words(
		sheet,
		x,
		y + stage.h - px(28),
		w,
		s,
		if view.keys then "Drag to turn it, wheel for closer" else "Swipe to turn it",
		{ size = 18, colour = Look.dim, align = "middle" }
	)
	y += stage.h + px(12)

	local facts: { Facts.Fact } = {}
	for _, fact in InspectLayout.facts(item) do
		-- It's a new one from a book: nothing is in it and nothing is broken.
		if fact.name == "Durability" and def and def.armor then
			table.insert(facts, { name = fact.name, value = tostring(def.armor.durability) })
		elseif
			fact.name ~= "Condition"
			and fact.name ~= "Loaded"
			and fact.name ~= "Found"
			and not (fact.name == "Magazine" and fact.value == "0")
		then
			table.insert(facts, fact)
		end
	end
	if def then
		table.insert(facts, { name = "In raids", value = Handbook.lies(def) })
		local xp = Collection.xp(def.id)
		if view.brought and xp > 0 then
			table.insert(facts, {
				name = "Brought out",
				value = if view.brought[def.id] then "Yes" else `Not yet, +{xp} experience`,
			})
		end
	end
	-- Two next to each other, or a long one on a line by itself.
	local half = (w - px(20)) // 2
	local names, column = px(118), 0
	for i, fact in facts do
		local needs = Look.width(fact.name, Look.small, s) + Look.width(fact.value, Look.small, s) + px(30)
		local long = needs > half
		if long and column == 1 then
			y, column = y + px(ROW), 0
		end
		local left, wide = x + column * (half + px(20)), if long then w else half
		table.insert(
			sheet,
			{ x = left, y = y + px(ROW) - 1, w = wide, h = 1, fill = Look.line, fade = 0.5 } :: any
		)
		Page.word(sheet, left, y, wide, px(ROW), s, fact.name, { size = Look.small, colour = Look.dim })
		local start = math.max(names, math.ceil(Look.width(fact.name, Look.small, s)) + px(14))
		Page.fit(sheet, left + start, y, wide - start, px(ROW), s, fact.value, {
			size = Look.small,
			align = "right",
		})
		column = if long then 0 else 1 - column
		if column == 0 or i == #facts then
			y += px(ROW)
		end
	end
	y += px(18)

	local foot = at.y + at.h - px(56)
	local sold = Handbook.sold(item.id, view.progress)
	local lately = view.lately
	if lately and def then
		table.insert(sold, 1, {
			text = `Players, {lately.count} sold lately`,
			more = `about {Sheet.number(math.max(1, math.floor(lately.mean * def.price + 0.5)))} Marks`,
			offers = item.id,
		})
	end
	local needed = Handbook.needed(item.id, view.progress, view.home)
	local with = Handbook.fits(item.id)
	local bottom = foot - px(12)
	-- One row of what goes with it has to stay free.
	local kept = if #with > 0 then px(40 + 18) + math.floor(w // FITS * LOW) else 0
	local heads = px(40 + 18) * (if #needed > 0 then 2 else 1) - px(18)
	local room = math.max(2, (bottom - y - kept - heads) // px(LINE))
	local other = math.min(#needed, math.max(1, room // 2))
	local first = math.max(1, math.min(#sold, room - other))
	y = lines(sheet, area, x, y, w, "Where to buy it", sold, first, "Nobody sells it. Find it in a raid.")
	y += px(18)
	if #needed > 0 then
		y = lines(sheet, area, x, y, w, "What it's for", needed, math.max(1, room - first))
		y += px(18)
	end
	if #with > 0 then
		local name = if def and def.gun
			then "What it takes"
			elseif Items.get(with[1]) and (Items.get(with[1]) :: Types.Def).gun then "Guns that take it"
			else "Goes together with"
		fits(sheet, area, { x = x, y = y, w = w, h = bottom - y }, name, with)
	end
	local buttons: { Look.Button } = {}
	if Market.shelf(item.id) then
		table.insert(buttons, { text = "On the market", action = { name = "offers", arg = item.id } })
	end
	if def and not def.money then
		local text = if view.wanted then "Not wanted any more" else "Put on wanted list"
		table.insert(buttons, { text = text, action = { name = "want", arg = item.id } })
	end
	local space = px(12)
	for i, button in buttons do
		local wide = (w + space) // #buttons - space
		button.middle = true
		Look.button(sheet, x + (i - 1) * (wide + space), foot + px(6), wide, px(50), s, button)
	end
	return stage
end

function HandbookLayout.solve(view: View): Out
	local sheet, area = Page.start(view.width, view.height)
	local px = area.px
	tree(sheet, area, view)
	local left = area.x + px(TREE + GAP)
	local right = area.x + area.w - px(CARD)
	local list = { x = left, y = area.y, w = right - px(GAP) - left, h = area.bottom - area.y }
	local all, at = things(sheet, area, view, list)
	local stage = { x = 0, y = 0, w = 0, h = 0 }
	if view.item then
		stage = card(sheet, area, view, { x = right, y = area.y, w = px(CARD), h = list.h })
		stage.h -= px(26) -- the words under it stay free
	end
	Page.finish(sheet, view.width, view.height, {
		page = "handbook",
		title = "Handbook",
		marks = view.money,
		notes = view.notes,
	})
	return {
		sheet = sheet,
		stage = stage,
		list = list,
		most = math.max(0, all - list.h),
		at = at,
	}
end

return HandbookLayout
