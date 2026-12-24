--!strict
-- The hideout page: the rooms on the left, the one you picked on the right.
local Deals = require("../Traders/Deals")
local Hideout = require("../Hideout")
local Items = require("../Items")
local Page = require("../Menu/Page")
local Sheet = require("../Menu/Sheet")
local Style = require("../Menu/Style")
local Widgets = require("../Menu/Widgets")

export type View = {
	width: number,
	height: number,
	notes: { [string]: string }?, -- for the tabs, see Menu/Page
	now: number, -- Unix time
	state: Hideout.State?, -- as it is at this time, see Hideout.at
	stash: Items.Item?,
	room: string,
	news: { string },
}

local HideoutLayout = {}

local GAP = 10
local PAD = 16
local LIST = 370 -- how wide the list of rooms is

local function name(id: string): string
	local def = Items.get(id)
	return if def then def.name else id
end

local function many(count: number, id: string): string
	return if count > 1 then `{Sheet.number(count)} x {name(id)}` else name(id)
end

-- What a room is doing, in a few words, and whether it needs a click.
local function status(state: Hideout.State, room: Hideout.Room, now: number): (string, boolean)
	local id = room.id
	local work, job = state.work[id], state.jobs[id]
	local ready = Hideout.ready(state, id, now)
	if work then
		return if ready then "Ready to open" else `Building, {Page.time(work - now)} left`, ready
	elseif job then
		return if ready then "Finished" else `Working, {Page.time(job.ready - now)} left`, ready
	elseif Hideout.level(state, id) == 0 then
		return "Not built", false
	elseif id == "generator" then
		local power = state.power
		return if power.on then `On, {Page.time(power.left)} left` else "Off", false
	elseif room.makes then
		local count = math.floor(state.made[id] or 0)
		return if count > 0 then `{count} to take out` else "Nothing yet", ready
	end
	return "", false
end

-- How far the work in a room is, 0 to 1, or nil when nothing goes on.
local function progress(state: Hideout.State, id: string, now: number): number?
	local work, job = state.work[id], state.jobs[id]
	local step = Hideout.next(state, id)
	local recipe = if job then Hideout.recipe(job.recipe) else nil
	if work and step then
		return 1 - (work - now) / math.max(1, step.time)
	elseif job and recipe then
		return 1 - (job.ready - now) / recipe.time
	end
	return nil
end

-- A thin bar along the foot of something, for how far it is.
local function foot(sheet: Sheet.Sheet, area: Page.Area, x: number, y: number, w: number, share: number)
	local h = math.max(2, area.px(3))
	Sheet.box(sheet, x, y - h, w, h, Style.line, 0.3)
	Sheet.box(sheet, x, y - h, math.floor(w * math.clamp(share, 0, 1)), h, Style.accent)
end

local function list(sheet: Sheet.Sheet, view: View, state: Hideout.State, area: Page.Area)
	local s, px = area.s, area.px
	local x, w = area.x, px(LIST)
	local y = Widgets.heading(sheet, x, area.y, w, s, "ROOMS")
	local h = math.min(px(112), (area.bottom - y) // #Hideout.list - px(GAP))
	local pad = px(PAD)
	for _, room in Hideout.list do
		local mine = room.id == view.room
		local text, ready = status(state, room, view.now)
		local level = Hideout.level(state, room.id)
		table.insert(
			sheet,
			{
				x = x,
				y = y,
				w = w,
				h = h,
				fill = if mine then Style.cell else Style.panel,
				low = if mine then Style.cellLow else Style.back,
				line = if mine then Style.accent else Style.line,
				action = { name = "room", arg = room.id },
			} :: Sheet.Element
		)
		Sheet.text(sheet, x + pad, y + h // 2 - px(27), w - pad * 2, room.name, {
			size = 18 * s,
			bold = true,
			colour = if level > 0 then Style.text else Style.dim,
		})
		if level > 0 then
			Sheet.text(sheet, x + pad, y + h // 2 - px(23), w - pad * 2, `Level {level}`, {
				size = 13 * s,
				align = "right",
				colour = if mine then Style.accent else Style.dim,
			})
		end
		Sheet.text(sheet, x + pad, y + h // 2 + px(3), w - pad * 2, text, {
			size = 14 * s,
			colour = if ready then Style.good else Style.dim,
		})
		local share = progress(state, room.id, view.now)
		if share then
			foot(sheet, area, x, y + h, w, share)
		end
		y += h + px(GAP)
	end
end

-- The next level: what it brings, what it costs. Returns where it ends.
local function upgrade(
	sheet: Sheet.Sheet,
	area: Page.Area,
	view: View,
	state: Hideout.State,
	stash: Items.Item,
	x: number,
	y: number,
	w: number
): number
	local step, level = Hideout.next(state, view.room), Hideout.level(state, view.room)
	if step == nil then
		return y
	end
	local s, px = area.s, area.px
	local h, pad = px(186), px(PAD)
	Widgets.panel(sheet, x, y, w, h, s)
	local title = if level == 0 then "Build it" else `Level {level + 1}`
	Sheet.text(sheet, x + pad, y + px(12), w - pad * 2, `{title}:  {step.gives}`, {
		size = 17 * s,
		bold = true,
	})
	local ready = state.work[view.room]
	local buttonW, buttonH = px(250), px(52)
	local buttonX, buttonY = x + w - pad - buttonW, y + h - pad - buttonH
	if ready then
		local done = view.now >= ready
		Sheet.text(
			sheet,
			x + pad,
			y + px(50),
			w - pad * 2,
			if done then "Everything is in place." else `Being built. Ready in {Page.time(ready - view.now)}.`,
			{ size = 15 * s, colour = Style.dim }
		)
		Sheet.button(
			sheet,
			buttonX,
			buttonY,
			buttonW,
			buttonH,
			"Open",
			if done then { name = "finish", arg = view.room } else nil,
			{ size = 17 * s, bold = true, fill = Style.accent }
		)
		foot(sheet, area, x, y + h, w, progress(state, view.room, view.now) or 1)
		return y + h
	end
	local money = Deals.has(stash, "marks") >= step.marks
	local enough = money
	local at, slot = x + pad, px(116)
	for _, need in step.goods do
		local have = Deals.has(stash, need.id)
		local def = Items.get(need.id)
		enough = enough and have >= need.count
		Widgets.slot(sheet, at, y + px(54), slot, slot, s, {
			label = if def then def.short else need.id,
			picture = need.id,
			note = `{have}/{need.count}`,
			problem = have < need.count,
		})
		sheet[#sheet].colour = if have >= need.count then Style.good else Style.bad
		at += slot + px(12)
	end
	local rightW = x + w - pad - at
	Sheet.text(sheet, at, y + px(46), rightW, `{Sheet.number(step.marks)} Marks`, {
		size = 21 * s,
		bold = true,
		align = "right",
		colour = if money then Style.text else Style.bad,
	})
	local blocked = Hideout.blocked(state, view.room)
	Sheet.text(sheet, at, y + px(80), rightW, blocked or `Takes {Page.time(step.time)}`, {
		size = 14 * s,
		align = "right",
		colour = if blocked then Style.bad else Style.dim,
	})
	Sheet.button(
		sheet,
		buttonX,
		buttonY,
		buttonW,
		buttonH,
		if level == 0 then "Build" else "Upgrade",
		if enough and blocked == nil then { name = "build", arg = view.room } else nil,
		{ size = 17 * s, bold = true, fill = Style.accent }
	)
	return y + h
end

type Line = {
	picture: string?,
	text: string,
	button: string,
	action: Sheet.Action?,
	share: number?, -- how far it is
}

-- One line with something to click at its end. Returns where the next one goes.
local function line(sheet: Sheet.Sheet, area: Page.Area, x: number, y: number, w: number, what: Line): number
	local s, px = area.s, area.px
	local h = px(76)
	Widgets.panel(sheet, x, y, w, h, s)
	local at = x + px(PAD)
	if what.picture then
		Page.thing(sheet, area, x + px(8), y + px(8), px(60), px(60), what.picture)
		at = x + px(84)
	end
	Sheet.text(sheet, at, y + px(25), x + w - at - px(220), what.text, { size = 16 * s })
	Sheet.button(sheet, x + w - px(204), y + px(16), px(190), px(44), what.button, what.action, {
		size = 15 * s,
	})
	if what.share then
		foot(sheet, area, x, y + h, w, what.share)
	end
	return y + h + px(GAP)
end

local function card(
	sheet: Sheet.Sheet,
	area: Page.Area,
	state: Hideout.State,
	stash: Items.Item,
	recipe: Hideout.Recipe,
	x: number,
	y: number,
	w: number,
	h: number,
	busy: boolean
)
	local s, px = area.s, area.px
	local open = Hideout.level(state, recipe.room) >= recipe.level
	local gives = recipe.gives
	Widgets.panel(sheet, x, y, w, h, s)
	local size = h - px(16)
	Page.thing(
		sheet,
		area,
		x + px(8),
		y + px(8),
		size,
		size,
		gives.id,
		if gives.count > 1 then tostring(gives.count) else nil
	)
	local tx, side = x + size + px(24), px(124)
	Sheet.text(sheet, tx, y + h // 2 - px(40), x + w - side - px(14) - tx, name(gives.id), {
		size = 16 * s,
		bold = true,
		colour = if open then Style.text else Style.dim,
	})
	-- What goes in: small tiles with how many of them you have.
	local has, small = true, px(38)
	for _, need in recipe.needs do
		local have = Deals.has(stash, need.id)
		has = has and have >= need.count
		Page.thing(sheet, area, tx, y + h // 2 - px(4), small, small, need.id)
		Sheet.text(sheet, tx + small + px(8), y + h // 2 + px(4), px(80), `{have}/{need.count}`, {
			size = 13 * s,
			colour = if not open then Style.dim elseif have >= need.count then Style.good else Style.bad,
		})
		tx += small + px(80)
	end
	local bx = x + w - side - px(10)
	if not open then
		Sheet.text(sheet, bx, y + h // 2 - px(10), side, `Level {recipe.level}`, {
			size = 14 * s,
			align = "middle",
			colour = Style.dim,
		})
		return
	end
	Sheet.text(sheet, bx, y + h // 2 - px(36), side, Page.time(Hideout.time(state, recipe)), {
		size = 13 * s,
		align = "middle",
		colour = Style.dim,
	})
	Sheet.button(
		sheet,
		bx,
		y + h // 2 - px(6),
		side,
		px(38),
		"Make",
		if has and not busy then { name = "make", arg = recipe.id } else nil,
		{ size = 15 * s }
	)
end

local function making(
	sheet: Sheet.Sheet,
	area: Page.Area,
	view: View,
	state: Hideout.State,
	stash: Items.Item,
	x: number,
	y: number,
	w: number
)
	local recipes: { Hideout.Recipe } = {}
	for _, recipe in Hideout.recipes do
		if recipe.room == view.room then
			table.insert(recipes, recipe)
		end
	end
	if #recipes == 0 then
		return
	end
	local px = area.px
	y = Widgets.heading(sheet, x, y + px(14), w, area.s, "MAKE THINGS")
	local job = state.jobs[view.room]
	local running = if job then Hideout.recipe(job.recipe) else nil
	if job and running then
		local done = view.now >= job.ready
		local what = many(running.gives.count, running.gives.id)
		y = line(sheet, area, x, y, w, {
			picture = running.gives.id,
			text = if done then `{what}, finished` else `{what}, ready in {Page.time(job.ready - view.now)}`,
			button = "Take it out",
			action = if done then { name = "collect", arg = view.room } else nil,
			share = progress(state, view.room, view.now),
		})
	end
	local busy = job ~= nil or state.work[view.room] ~= nil
	local gap = px(GAP)
	local cardW, rows = (w - gap) // 2, math.ceil(#recipes / 2)
	local h = math.min(px(104), (area.bottom - y + gap) // rows - gap)
	for i, recipe in recipes do
		local cx, cy = x + (i - 1) % 2 * (cardW + gap), y + (i - 1) // 2 * (h + gap)
		card(sheet, area, state, stash, recipe, cx, cy, cardW, h, busy)
	end
end

function HideoutLayout.solve(view: View): Sheet.Sheet
	local sheet, area = Page.start(view.width, view.height)
	local state, stash = view.state, view.stash
	if state == nil or stash == nil then
		Page.loading(sheet, area)
		Page.finish(
			sheet,
			view.width,
			view.height,
			{ page = "hideout", notes = view.notes, news = view.news }
		)
		return sheet
	end
	local s, px = area.s, area.px
	list(sheet, view, state, area)
	local room = assert(Hideout.room(view.room), view.room)
	local x = area.x + px(LIST + 46)
	local w = area.x + area.w - x
	local level = Hideout.level(state, room.id)
	local y = Widgets.heading(
		sheet,
		x,
		area.y,
		w,
		s,
		string.upper(room.name),
		if level > 0 then `Level {level} of {#room.steps}` else "Not built"
	)
	Sheet.text(sheet, x, y, w, room.about, { size = 14 * s, colour = Style.dim })
	y = upgrade(sheet, area, view, state, stash, x, y + px(32), w) + px(GAP)
	if room.id == "generator" and level > 0 then
		local power = state.power
		y = line(sheet, area, x, y, w, {
			text = if power.left > 0 then `Fuel for {Page.time(power.left)}` else "The tank is empty",
			button = if power.on then "Switch off" else "Switch on",
			action = if power.left > 0 then { name = "switch", arg = room.id } else nil,
		})
		local cans = Deals.has(stash, Hideout.FUEL)
		line(sheet, area, x, y, w, {
			picture = Hideout.FUEL,
			text = `{name(Hideout.FUEL)}, {cans} in your stash`,
			button = "Fill up",
			action = if cans > 0 and Hideout.fits(state) then { name = "fuel", arg = room.id } else nil,
		})
	elseif room.makes and level > 0 then
		local makes = room.makes
		local count = math.floor(state.made[room.id] or 0)
		local off = if state.power.on then "" else ". The power is off"
		line(sheet, area, x, y, w, {
			picture = makes.id,
			text = `{name(makes.id)}: {count} of {makes.most[level]}{off}`,
			button = "Take them out",
			action = if count > 0 then { name = "collect", arg = room.id } else nil,
		})
	else
		making(sheet, area, view, state, stash, x, y, w)
	end
	Page.finish(sheet, view.width, view.height, {
		page = "hideout",
		notes = view.notes,
		marks = Deals.has(stash, "marks"),
		news = view.news,
	})
	return sheet
end

return HideoutLayout
