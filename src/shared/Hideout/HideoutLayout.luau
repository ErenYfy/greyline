--!strict
-- What lies over the 3D hideout (client/HideoutPlace): a name on every room when
-- looking in from above, a key when walking, and the panel of the room you use.
local Deals = require("../Traders/Deals")
local Hideout = require("../Hideout")
local ExtrasLayout = require("./ExtrasLayout")
local Items = require("../Items")
local Page = require("../Menu/Page")
local Rows = require("./Rows")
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
	person: Items.Item?,
	who: Hideout.Who?,
	pause: number?, -- of the runner, see Extras.away
	picked: { string }?, -- for the hatch: uids
	page: number?, -- of the things from the stash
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

local GAP, PAD = Rows.GAP, Rows.PAD
local LABEL = { w = 172, h = 46 }
local INDEX = 210 -- the list of all stations beside the panel
local PANEL = 820 -- how wide a room's panel is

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
		return "", false
	elseif id == "generator" then
		local power = state.power
		return if power.on then `On, {Page.time(Hideout.lasts(state))} left` else "Off", false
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
	elseif job then
		local took = job.took or (if recipe then recipe.time else 1)
		return 1 - (job.ready - now) / math.max(1, took)
	end
	return nil
end

type Label = { room: Hideout.Room, x: number, y: number }

-- Moves names that lie on each other apart, up and down.
local function part(all: { Label }, w: number, h: number)
	for _ = 1, 12 do
		local moved = false
		for i, a in all do
			for k = i + 1, #all do
				local b = all[k]
				local over = h - math.abs(a.y - b.y)
				if math.abs(a.x - b.x) < w and over > 0.5 then
					local up, down = if a.y <= b.y then a else b, if a.y <= b.y then b else a
					up.y -= over / 2
					down.y += over / 2
					moved = true
				end
			end
		end
		if not moved then
			return
		end
	end
end

-- Whether you have all it takes for the next level.
local function can(view: View, state: Hideout.State, id: string): boolean
	local step, stash = Hideout.next(state, id), view.stash
	if step == nil or stash == nil or Hideout.blocked(state, id, view.who) then
		return false
	end
	for _, need in step.goods do
		if Deals.has(stash, need.id) < need.count then
			return false
		end
	end
	return Deals.has(stash, "marks") >= step.marks
end

-- What a station's name says under it, and in which colour.
local function under(view: View, state: Hideout.State, room: Hideout.Room): (string, Style.Colour)
	local text, ready = status(state, room, view.now)
	if ready then
		return text, Style.good
	elseif state.work[room.id] == nil and can(view, state, room.id) then
		return if Hideout.level(state, room.id) == 0 then "You can build it" else "You can upgrade it",
			Style.accent
	elseif text ~= "" then
		return text, Style.dim
	elseif Hideout.level(state, room.id) == 0 then
		return "Not built", Style.dim
	end
	return `Level {Hideout.level(state, room.id)}`, Style.dim
end

-- A name with what the station is doing, on the station itself.
local function labels(sheet: Sheet.Sheet, view: View, state: Hideout.State, area: Page.Area)
	local s, px = area.s, area.px
	local w, h, pad = px(LABEL.w), px(LABEL.h), px(10)
	local all: { Label } = {}
	for i, room in Hideout.list do
		-- In rows until the camera has said where they are.
		local spot = view.spots and view.spots[room.id]
			or {
				x = view.width * (0.1 + 0.16 * ((i - 1) % 6)),
				y = view.height * (0.2 + 0.14 * ((i - 1) // 6)),
			}
		local x = math.clamp(spot.x - w / 2, 0, view.width - w)
		table.insert(all, { room = room, x = x, y = spot.y - h / 2 })
	end
	part(all, w + px(4), h + px(4))
	for _, label in all do
		local room = label.room
		local text, colour = under(view, state, room)
		local level = Hideout.level(state, room.id)
		local x = math.floor(label.x)
		local y = math.floor(math.clamp(label.y, area.y, area.bottom - h - px(56)))
		table.insert(
			sheet,
			{
				x = x,
				y = y,
				w = w,
				h = h,
				fill = Style.cell,
				low = Style.cellLow,
				fade = if level > 0 then 0.12 else 0.35,
				line = if colour == Style.dim then Style.line else colour,
				action = { name = "room", arg = room.id },
			} :: Sheet.Element
		)
		Sheet.text(sheet, x + pad, y + px(6), w - pad * 2, room.name, {
			size = 14 * s,
			bold = true,
			colour = if level > 0 then Style.text else Style.dim,
		})
		Sheet.text(sheet, x + pad, y + px(25), w - pad * 2, text, { size = 11.5 * s, colour = colour })
		local share = progress(state, room.id, view.now)
		if share then
			Rows.foot(sheet, area, x, y + h, w, share)
		end
	end
end

-- All stations in a list, one click away.
local function index(
	sheet: Sheet.Sheet,
	view: View,
	state: Hideout.State,
	area: Page.Area,
	x: number,
	open: string
)
	local s, px = area.s, area.px
	local w, gap = px(INDEX), px(3)
	local step = (area.bottom - area.y + gap) / #Hideout.list
	for i, room in Hideout.list do
		local y = area.y + math.floor((i - 1) * step)
		local h = area.y + math.floor(i * step) - gap - y
		local on, level = room.id == open, Hideout.level(state, room.id)
		local _, colour = under(view, state, room)
		table.insert(
			sheet,
			{
				x = x,
				y = y,
				w = w,
				h = h,
				fill = if on then Style.cell else Style.panel,
				low = if on then Style.cellLow else Style.back,
				line = if on then Style.accent else Style.line,
				text = room.name,
				inset = px(10),
				size = 13 * s,
				bold = on,
				colour = if on
					then Style.accentHigh
					elseif colour ~= Style.dim then colour
					elseif level > 0 then Style.text
					else Style.dim,
				action = { name = "room", arg = room.id },
			} :: Sheet.Element
		)
		Sheet.text(sheet, x, y + math.floor(h / 2 - 8 * s), w - px(10), `{level}/{#room.steps}`, {
			size = 12 * s,
			align = "right",
			colour = if level > 0 then Style.accent else Style.dim,
		})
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
	local asks = Hideout.asks(state, id, view.who)
	local pad = px(PAD)
	local h = px(186 + (if #asks > 0 and state.work[id] == nil then 40 else 0))
	Widgets.panel(sheet, x, y, w, h, s)
	local title = if level == 0 then "Build it" else `Level {level + 1}`
	Sheet.text(sheet, x + pad, y + px(12), w - pad * 2, `{title}:  {step.gives}`, {
		size = 17 * s,
		bold = true,
	})
	local ready = state.work[id]
	-- What has to be there first. A click on a station goes there.
	if ready == nil and #asks > 0 then
		local gap = px(6)
		local each = (w - pad * 2 + gap) // #asks
		for i, ask in asks do
			table.insert(
				sheet,
				{
					x = x + pad + (i - 1) * each,
					y = y + px(46),
					w = each - gap,
					h = px(30),
					fill = Style.back,
					fade = 0.3,
					line = if ask.met then Style.good else Style.bad,
					text = string.upper(string.sub(ask.text, 1, 1)) .. string.sub(ask.text, 2),
					size = 12.5 * s,
					colour = if ask.met then Style.good else Style.bad,
					align = "middle",
					action = if ask.room then { name = "room", arg = ask.room } else nil,
				} :: Sheet.Element
			)
		end
	end
	local below = y + h - px(186) -- where the goods and the price are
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
		Rows.foot(sheet, area, x, y + h, w, progress(state, id, view.now) or 1)
		return y + h
	end
	local money = Deals.has(stash, "marks") >= step.marks
	local enough = money
	local at, slot = x + pad, px(116)
	for _, need in step.goods do
		local have = Deals.has(stash, need.id)
		local def = Items.get(need.id)
		enough = enough and have >= need.count
		Widgets.slot(sheet, at, below + px(54), slot, slot, s, {
			label = if def then def.short else need.id,
			picture = need.id,
			note = `{have}/{need.count}`,
			problem = have < need.count,
		})
		sheet[#sheet].colour = if have >= need.count then Style.good else Style.bad
		at += slot + px(12)
	end
	local rightW = x + w - pad - at
	Sheet.text(sheet, at, below + px(46), rightW, `{Sheet.number(step.marks)} Marks`, {
		size = 21 * s,
		bold = true,
		align = "right",
		colour = if money then Style.text else Style.bad,
	})
	local blocked = Hideout.blocked(state, id, view.who)
	Sheet.text(sheet, at, below + px(80), rightW, blocked or `Takes {Page.time(step.time)}`, {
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
	Sheet.text(sheet, tx, middle - px(21), textW, Rows.name(gives.id), {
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
		local what = Rows.many(running.gives.count, running.gives.id)
		y = Rows.line(sheet, area, x, y, w, {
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
	local list = x - px(INDEX + 22)
	local pad = px(22)
	Sheet.box(sheet, list - pad, 0, view.width - list + pad, view.height, Style.back, 0.08)
	Sheet.box(sheet, list - pad, 0, 1, view.height, Style.line)
	index(sheet, view, state, area, list, id)
	local y = area.y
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
	local look: ExtrasLayout.Look = {
		now = view.now,
		state = state,
		stash = stash,
		person = view.person,
		skills = if view.who then view.who.skills else nil,
		pause = view.pause,
		picked = view.picked or {},
		page = view.page or 0,
	}
	if ExtrasLayout.draw(sheet, area, look, id, { x = x, y = y + px(8), w = w }) then
		return
	elseif id == "generator" and level > 0 then
		local power = state.power
		y = Rows.line(sheet, area, x, y, w, {
			text = if power.left > 0
				then `Fuel for {Page.time(Hideout.lasts(state))}`
				else "The tank is empty",
			button = if power.on then "Switch off" else "Switch on",
			action = if power.left > 0 then { name = "switch", arg = id } else nil,
		})
		local cans = Deals.has(stash, Hideout.FUEL)
		Rows.line(sheet, area, x, y, w, {
			picture = Hideout.FUEL,
			text = `{Rows.name(Hideout.FUEL)}, {cans} in your stash`,
			button = "Fill up",
			action = if cans > 0 and Hideout.fits(state) then { name = "fuel", arg = id } else nil,
		})
	elseif room.makes and level > 0 then
		local makes = room.makes
		local count = math.floor(state.made[id] or 0)
		local off = if state.power.on then "" else ". The power is off"
		Rows.line(sheet, area, x, y, w, {
			picture = makes.id,
			text = `{Rows.name(makes.id)}: {count} of {makes.most[level]}{off}`,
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
			button(sheet, area, area.x, "All stations", "above")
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
