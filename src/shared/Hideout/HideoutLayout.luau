--!strict
-- What lies over the 3D hideout (client/HideoutPlace): a name on every room when
-- looking in from above, a key when walking, and the panel of the room you use.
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
	room: string?, -- its panel is open
	walking: boolean?,
	device: string?, -- "mouse", "touch" or "pad"
	use: string?, -- the key for that, "[F]"; prompts look it up themselves
	near: string?, -- the room you can use from where you walk
	offer: string?, -- what the key does on the range
	armed: boolean?, -- with a gun in the hands
	spots: { [string]: { x: number, y: number } }?, -- where rooms are on the screen
	news: { string },
}

local HideoutLayout = {}

local GAP = 10
local PAD = 16
local LABEL = { w = 250, h = 62 }
local PANEL = 820 -- how wide a room's panel is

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

-- Where the names go until the camera has said where the rooms are.
local function spotOf(view: View, i: number, id: string): (number, number)
	local spot = view.spots and view.spots[id]
	if spot then
		return spot.x, spot.y
	end
	return view.width * (0.2 + 0.3 * ((i - 1) % 3)), view.height * (0.35 + 0.35 * ((i - 1) // 3))
end

-- A name with what the room is doing, on the room itself.
local function labels(sheet: Sheet.Sheet, view: View, state: Hideout.State, area: Page.Area)
	local s, px = area.s, area.px
	local w, h, pad = px(LABEL.w), px(LABEL.h), px(14)
	for i, room in Hideout.list do
		local text, ready = status(state, room, view.now)
		local level = Hideout.level(state, room.id)
		local sx, sy = spotOf(view, i, room.id)
		local x = math.floor(math.clamp(sx - w / 2, 0, view.width - w))
		local y = math.floor(math.clamp(sy - h / 2, area.y, area.bottom - h))
		table.insert(
			sheet,
			{
				x = x,
				y = y,
				w = w,
				h = h,
				fill = Style.cell,
				low = Style.cellLow,
				fade = 0.12,
				line = if ready then Style.good else Style.line,
				action = { name = "room", arg = room.id },
			} :: Sheet.Element
		)
		Sheet.text(sheet, x + pad, y + px(8), w - pad * 2, room.name, {
			size = 17 * s,
			bold = true,
			colour = if level > 0 then Style.text else Style.dim,
		})
		if level > 0 then
			Sheet.text(sheet, x + pad, y + px(11), w - pad * 2, `Level {level}`, {
				size = 12 * s,
				align = "right",
				colour = Style.accent,
			})
		end
		Sheet.text(sheet, x + pad, y + px(33), w - pad * 2, text, {
			size = 13 * s,
			colour = if ready then Style.good else Style.dim,
		})
		local share = progress(state, room.id, view.now)
		if share then
			foot(sheet, area, x, y + h, w, share)
		end
	end
end

-- The next level: what it brings, what it costs. Returns where it ends.
local function upgrade(
	sheet: Sheet.Sheet,
	area: Page.Area,
	view: View,
	id: string,
	state: Hideout.State,
	stash: Items.Item,
	x: number,
	y: number,
	w: number
): number
	local step, level = Hideout.next(state, id), Hideout.level(state, id)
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
	local ready = state.work[id]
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
			if done then { name = "finish", arg = id } else nil,
			{ size = 17 * s, bold = true, fill = Style.accent }
		)
		foot(sheet, area, x, y + h, w, progress(state, id, view.now) or 1)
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
	local blocked = Hideout.blocked(state, id)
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
		if enough and blocked == nil then { name = "build", arg = id } else nil,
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

-- One thing to make: what comes out, what goes in, how long it takes.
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
	local size, middle = h - px(12), y + h // 2
	Page.thing(
		sheet,
		area,
		x + px(6),
		y + px(6),
		size,
		size,
		gives.id,
		if gives.count > 1 then tostring(gives.count) else nil
	)
	local side = px(124)
	local tx, bx = x + px(84), x + w - side - px(10)
	-- What goes in: small tiles with how many of them you have.
	local has, small, step = true, math.min(size, px(44)), px(98)
	local nx = bx - step * 3
	for _, need in recipe.needs do
		local have = Deals.has(stash, need.id)
		has = has and have >= need.count
		Page.thing(sheet, area, nx, middle - small // 2, small, small, need.id)
		Sheet.text(sheet, nx + small + px(7), middle - px(10), step - small - px(9), `{have}/{need.count}`, {
			size = 13 * s,
			colour = if not open then Style.dim elseif have >= need.count then Style.good else Style.bad,
		})
		nx += step
	end
	local textW = bx - step * 3 - px(10) - tx
	Sheet.text(sheet, tx, middle - px(21), textW, name(gives.id), {
		size = 15 * s,
		bold = true,
		colour = if open then Style.text else Style.dim,
	})
	Sheet.text(sheet, tx, middle + px(1), textW, Page.time(Hideout.time(state, recipe)), {
		size = 13 * s,
		colour = Style.dim,
	})
	if not open then
		Sheet.text(sheet, bx, middle - px(10), side, `Level {recipe.level}`, {
			size = 14 * s,
			align = "middle",
			colour = Style.dim,
		})
		return
	end
	Sheet.button(
		sheet,
		bx,
		middle - px(19),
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
	id: string,
	state: Hideout.State,
	stash: Items.Item,
	x: number,
	y: number,
	w: number
)
	local recipes: { Hideout.Recipe } = {}
	for _, recipe in Hideout.recipes do
		if recipe.room == id then
			table.insert(recipes, recipe)
		end
	end
	if #recipes == 0 then
		return
	end
	local px = area.px
	y = Widgets.heading(sheet, x, y + px(14), w, area.s, "MAKE THINGS")
	local job = state.jobs[id]
	local running = if job then Hideout.recipe(job.recipe) else nil
	if job and running then
		local done = view.now >= job.ready
		local what = many(running.gives.count, running.gives.id)
		y = line(sheet, area, x, y, w, {
			picture = running.gives.id,
			text = if done then `{what}, finished` else `{what}, ready in {Page.time(job.ready - view.now)}`,
			button = "Take it out",
			action = if done then { name = "collect", arg = id } else nil,
			share = progress(state, id, view.now),
		})
	end
	local busy = job ~= nil or state.work[id] ~= nil
	local gap = px(8)
	local h = math.min(px(76), (area.bottom - y + gap) // #recipes - gap)
	for i, recipe in recipes do
		card(sheet, area, state, stash, recipe, x, y + (i - 1) * (h + gap), w, h, busy)
	end
end

-- The panel of one room, on the right.
local function panel(
	sheet: Sheet.Sheet,
	view: View,
	id: string,
	state: Hideout.State,
	stash: Items.Item,
	area: Page.Area
)
	local s, px = area.s, area.px
	local room = assert(Hideout.room(id), id)
	local w = px(PANEL)
	local x = area.x + area.w - w
	local pad = px(26)
	Sheet.box(sheet, x - pad, 0, view.width - x + pad, view.height, Style.back, 0.08)
	Sheet.box(sheet, x - pad, 0, 1, view.height, Style.line)
	-- The other rooms, one click away.
	local chips, active = {}, 0
	for i, each in Hideout.list do
		active = if each.id == id then i else active
		table.insert(chips, { text = each.name, action = { name = "room", arg = each.id } })
	end
	local y = Page.chips(sheet, area, x, area.y - px(12), w, #chips, chips, active) + px(12)
	local level = Hideout.level(state, id)
	y = Widgets.heading(
		sheet,
		x,
		y,
		w,
		s,
		string.upper(room.name),
		if level > 0 then `Level {level} of {#room.steps}` else "Not built"
	)
	Sheet.text(sheet, x, y, w, room.about, { size = 14 * s, colour = Style.dim })
	y = upgrade(sheet, area, view, id, state, stash, x, y + px(32), w) + px(GAP)
	if id == "generator" and level > 0 then
		local power = state.power
		y = line(sheet, area, x, y, w, {
			text = if power.left > 0 then `Fuel for {Page.time(power.left)}` else "The tank is empty",
			button = if power.on then "Switch off" else "Switch on",
			action = if power.left > 0 then { name = "switch", arg = id } else nil,
		})
		local cans = Deals.has(stash, Hideout.FUEL)
		line(sheet, area, x, y, w, {
			picture = Hideout.FUEL,
			text = `{name(Hideout.FUEL)}, {cans} in your stash`,
			button = "Fill up",
			action = if cans > 0 and Hideout.fits(state) then { name = "fuel", arg = id } else nil,
		})
	elseif room.makes and level > 0 then
		local makes = room.makes
		local count = math.floor(state.made[id] or 0)
		local off = if state.power.on then "" else ". The power is off"
		line(sheet, area, x, y, w, {
			picture = makes.id,
			text = `{name(makes.id)}: {count} of {makes.most[level]}{off}`,
			button = "Take them out",
			action = if count > 0 then { name = "collect", arg = id } else nil,
		})
	else
		making(sheet, area, view, id, state, stash, x, y, w)
	end
end

local function button(sheet: Sheet.Sheet, area: Page.Area, x: number, text: string, action: string)
	local px = area.px
	Sheet.button(sheet, x, area.bottom - px(52), px(250), px(52), text, { name = action, arg = "" }, {
		size = 17 * area.s,
		bold = true,
		fill = Style.accent,
	})
end

-- What the keys do while you walk. The mouse turns your head, so there are no
-- tabs to click.
local function walkKeys(view: View): { Widgets.Key }
	if view.device == "pad" then
		return if view.armed
			then {
				{ key = "X", text = "Reload" },
				{ key = "LEFT", text = "Fire mode" },
				{ key = "B", text = "Put it down" },
			}
			else {
				{ key = "LS", text = "Walk, press to run" },
				{ key = "RS", text = "Look" },
				{ key = "B", text = "Look from above" },
			}
	end
	return if view.armed
		then {
			{ key = "R", text = "Reload" },
			{ key = "B", text = "Fire mode" },
			{ key = "3", text = "Put it down" },
			{ key = "BACKSPACE", text = "Look from above" },
		}
		else {
			{ key = "W A S D", text = "Walk" },
			{ key = "SHIFT", text = "Run" },
			{ key = "BACKSPACE", text = "Look from above" },
		}
end

function HideoutLayout.solve(view: View): Sheet.Sheet
	local state, stash = view.state, view.stash
	local loaded = state ~= nil and stash ~= nil
	local sheet, area = Page.start(view.width, view.height, loaded)
	local px, use = area.px, view.use or "[F]"
	local keys: { Widgets.Key } = {}
	if state == nil or stash == nil then
		Page.loading(sheet, area)
	elseif view.room then
		panel(sheet, view, view.room, state, stash, area)
		if view.walking then
			button(sheet, area, area.x, "Walk on", "walk")
			if view.device == "mouse" or view.device == nil then
				keys = { { key = string.match(use, "%[(.-)%]") or "F", text = "Walk on" } }
			end
		else
			button(sheet, area, area.x, "All rooms", "above")
		end
	elseif view.walking then
		local near = if view.near then Hideout.room(view.near) else nil
		if view.offer then
			Widgets.prompt(
				sheet,
				view.width // 2,
				math.floor(view.height * 0.84),
				area.s,
				`[F]  {view.offer}`
			)
		elseif near then
			Widgets.prompt(sheet, view.width // 2, math.floor(view.height * 0.62), area.s, `[F]  {near.name}`)
			local text, ready = status(state, near, view.now)
			if text ~= "" then
				Widgets.prompt(
					sheet,
					view.width // 2,
					math.floor(view.height * 0.62) + px(34),
					area.s,
					text,
					if ready then Style.good else Style.dim
				)
			end
		end
		Widgets.foot(sheet, view.width, view.height, area.s, walkKeys(view))
		return sheet
	else
		labels(sheet, view, state, area)
		if view.device ~= "touch" then -- a phone has no stick to walk with
			button(sheet, area, area.x, "Walk around", "walk")
		end
	end
	Page.finish(sheet, view.width, view.height, {
		page = "hideout",
		notes = view.notes,
		marks = if stash then Deals.has(stash, "marks") else nil,
		news = view.news,
		keys = keys,
	})
	return sheet
end

return HideoutLayout
