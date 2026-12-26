--!strict
-- What lies over the 3D hideout (client/HideoutPlace): a name on every room when
-- looking in from above with a list of what goes on, a key when walking, and the
-- panel of the room you use. In the new look (Menu/Look).
local Deals = require("../Traders/Deals")
local Hideout = require("../Hideout")
local ExtrasLayout = require("./ExtrasLayout")
local Items = require("../Items")
local LootRoll = require("../Inventory/LootRoll")
local Look = require("../Menu/Look")
local Page = require("../Menu/Page")
local Rows = require("./Rows")
local Sheet = require("../Menu/Sheet")
local Style = require("../Menu/Style")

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
local LABEL = 34 -- how high a station's name is
local LIST = 400 -- how wide the list of what goes on is
local INDEX = 240 -- the list of all stations beside the panel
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

type Label = { room: Hideout.Room, x: number, y: number, w: number }

-- Moves names that lie on each other apart, up and down.
local function part(all: { Label }, gap: number, h: number)
	for _ = 1, 12 do
		local moved = false
		for i, a in all do
			for k = i + 1, #all do
				local b = all[k]
				local over = h - math.abs(a.y - b.y)
				if a.x < b.x + b.w + gap and b.x < a.x + a.w + gap and over > 0.5 then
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

-- "ready" waits for a click, "work" goes on by itself, "can" could be built now.
type Going = "ready" | "work" | "can"

local function going(view: View, state: Hideout.State, id: string): Going?
	if Hideout.ready(state, id, view.now) then
		return "ready"
	elseif state.work[id] or state.jobs[id] then
		return "work"
	end
	return if can(view, state, id) then "can" else nil
end

local COLOURS: { [string]: Style.Colour } = { ready = Look.amber, work = Look.bone, can = Look.good }

-- A name on the station itself, with its level. The colour on its edge says
-- whether something goes on there; the list says what.
local function labels(sheet: Sheet.Sheet, view: View, state: Hideout.State, area: Page.Area)
	local s, px = area.s, area.px
	local h, pad = px(LABEL), px(10)
	local all: { Label } = {}
	for i, room in Hideout.list do
		if view.spots and view.spots[room.id] == nil then
			continue -- nobody knows of it yet
		end
		-- In rows until the camera has said where they are.
		local spot = view.spots and view.spots[room.id]
			or {
				x = view.width * (0.3 + 0.13 * ((i - 1) % 6)),
				y = view.height * (0.2 + 0.14 * ((i - 1) // 6)),
			}
		local w = Look.width(room.name, Look.small, s) + pad * 2 + px(22)
		local x = math.clamp(spot.x - w / 2, 0, view.width - w)
		table.insert(all, { room = room, x = x, y = spot.y - h / 2, w = w })
	end
	part(all, px(4), h + px(4))
	for _, label in all do
		local room, w = label.room, label.w
		local level, what = Hideout.level(state, room.id), going(view, state, room.id)
		local x = math.floor(label.x)
		local y = math.floor(math.clamp(label.y, area.y, area.bottom - h))
		table.insert(
			sheet,
			{
				x = x,
				y = y,
				w = w,
				h = h,
				fill = Look.back,
				fade = if level > 0 then 0.15 else 0.28,
				line = if what then COLOURS[what] else Look.line,
				over = Look.bone,
				overText = Look.ink,
				text = room.name,
				look = true,
				size = Look.small * s,
				inset = pad,
				bold = level > 0,
				colour = if level > 0 then Look.text else Look.dim,
				action = { name = "room", arg = room.id },
			} :: Sheet.Element
		)
		if what then
			Sheet.box(sheet, x, y, px(5), h, COLOURS[what])
		end
		if level > 0 then
			Look.words(sheet, x, y + px(4), w - pad, s, tostring(level), {
				size = Look.small,
				colour = Look.dim,
				align = "right",
			})
		end
		local share = progress(state, room.id, view.now)
		if share then
			Rows.foot(sheet, area, x, y + h, w, share)
		end
	end
end

local GROUPS: { { what: Going, title: string } } = {
	{ what = "ready", title = "Waits for you" },
	{ what = "work", title = "At work" },
	{ what = "can", title = "You can build" },
}

-- What goes on in the whole hideout, one click away.
local function overview(sheet: Sheet.Sheet, view: View, state: Hideout.State, area: Page.Area)
	local s, px = area.s, area.px
	local x, w, row = area.x, px(LIST), px(42)
	local soft = px(190)
	Sheet.box(sheet, 0, 0, x + w, view.height, Look.back, 0.18)
	table.insert(
		sheet,
		{ x = x + w, y = 0, w = soft, h = view.height, fill = Look.back, fade = 0.18, fades = "right" } :: any
	)
	local y = area.y
	local power, built, most = state.power, 0, 0
	for _, room in Hideout.list do
		built += Hideout.level(state, room.id)
		most += #room.steps
	end
	Look.words(sheet, x, y, w, s, "Built", { colour = Look.dim })
	y = Look.words(sheet, x, y, w, s, `{built} of {most} levels`, { bold = true, align = "right" }) + px(4)
	Look.words(sheet, x, y, w, s, "Power", { colour = Look.dim })
	local on = power.on and power.left > 0
	y = Look.words(sheet, x, y, w, s, if on then `{Page.time(Hideout.lasts(state))} left` else "Off", {
		bold = true,
		align = "right",
		colour = if on then Look.text else Look.bad,
	}) + px(26)
	local foot = area.bottom - px(70)
	for _, group in GROUPS do
		local rooms: { Hideout.Room } = {}
		for _, room in Hideout.list do
			local seen = view.spots == nil or (view.spots :: any)[room.id] ~= nil
			if seen and going(view, state, room.id) == group.what then
				table.insert(rooms, room)
			end
		end
		if #rooms == 0 or y + px(40) + row > foot then
			continue
		end
		y = Look.heading(sheet, x, y, w, s, group.title)
		for i, room in rooms do
			local fits = (foot - y) // row
			if fits <= 1 and i < #rooms then
				y = Look.words(sheet, x, y, w, s, `and {#rooms - i + 1} more`, { colour = Look.dim })
				break
			end
			local note = if group.what == "can"
				then (if Hideout.level(state, room.id) == 0
					then "New"
					else `Level {Hideout.level(state, room.id) + 1}`)
				else (status(state, room, view.now))
			Look.button(sheet, x, y, w, row - px(4), s, {
				text = room.name,
				note = note,
				noteColour = COLOURS[group.what],
				action = { name = "room", arg = room.id },
			})
			local share = progress(state, room.id, view.now)
			if share then
				Rows.foot(sheet, area, x, y + row - px(4), w, share)
			end
			y += row
		end
		y += px(20)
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
	local w, gap = px(INDEX), px(2)
	local step = (area.bottom - area.y + gap) / #Hideout.list
	for i, room in Hideout.list do
		local y = area.y + math.floor((i - 1) * step)
		local h = area.y + math.floor(i * step) - gap - y
		local on, level = room.id == open, Hideout.level(state, room.id)
		local what = going(view, state, room.id)
		table.insert(
			sheet,
			{
				x = x,
				y = y,
				w = w,
				h = h,
				fill = if on then Look.bone else Look.panel,
				fade = if on then nil else 0.25,
				over = if on then nil else Look.line,
				text = room.name,
				look = true,
				flat = on,
				inset = px(12),
				size = Look.small * s,
				bold = on or level > 0,
				colour = if on then Look.ink elseif level > 0 then Look.text else Look.dim,
				action = { name = "room", arg = room.id },
			} :: Sheet.Element
		)
		if what then
			Sheet.box(sheet, x, y, px(5), h, COLOURS[what])
		end
		local size = Look.small * s
		table.insert(
			sheet,
			{
				x = x,
				y = y,
				w = w - px(10),
				h = h,
				text = `{level}/{#room.steps}`,
				look = true,
				flat = on,
				size = size,
				align = "right",
				colour = if on then Look.ink else Look.dim,
			} :: Sheet.Element
		)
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
	local asks = if state.work[id] == nil then Hideout.asks(state, id, view.who) else {}
	local pad, inner = px(PAD), w - px(PAD) * 2
	local askRow = px(38)
	local ready = state.work[id]
	local h = px(if ready then 132 else 216) + math.ceil(#asks / 2) * askRow
	Look.surface(sheet, x, y, w, h)
	local title = if level == 0 then "Build it" else `Level {level + 1}`
	local titleW = Look.width(title, Look.head, s) + px(18)
	Look.words(sheet, x + pad, y + px(12), titleW, s, title, { size = Look.head, bold = true })
	Look.words(sheet, x + pad + titleW, y + px(14), inner - titleW, s, step.gives, {
		size = if string.len(step.gives) > 48 then Look.small else Look.body,
		colour = Look.dim,
	})
	-- What has to be there first. A click on a station goes there.
	local each = (inner + px(10)) // 2
	for i, ask in asks do
		local ax = x + pad + (i - 1) % 2 * each
		local ay = y + px(54) + (i - 1) // 2 * askRow
		local text = string.upper(string.sub(ask.text, 1, 1)) .. string.sub(ask.text, 2)
		Look.button(sheet, ax, ay, each - px(10), askRow - px(6), s, {
			text = text,
			size = Look.small,
			quiet = true,
			note = if ask.met then "Done" else "Missing",
			noteColour = if ask.met then Look.good else Look.bad,
			action = if ask.room then { name = "room", arg = ask.room } else nil,
		})
	end
	local buttonW, buttonH = px(230), px(54)
	local buttonX, buttonY = x + w - pad - buttonW, y + h - pad - buttonH
	if ready then
		local done = view.now >= ready
		local text = if done
			then "Everything is in place"
			else `Being built, {Page.time(ready - view.now)} left`
		Look.words(sheet, x + pad, buttonY + px(12), inner - buttonW - px(12), s, text)
		Look.button(sheet, buttonX, buttonY, buttonW, buttonH, s, {
			text = "Open",
			main = true,
			middle = true,
			action = if done then { name = "finish", arg = id } else nil,
		})
		Rows.foot(sheet, area, x, y + h, w, progress(state, id, view.now) or 1)
		return y + h
	end
	local money = Deals.has(stash, "marks") >= step.marks
	local enough = money
	local slot = px(104)
	local at, below = x + pad, y + h - pad - slot - px(28)
	for _, need in step.goods do
		local have = Deals.has(stash, need.id)
		local def = Items.get(need.id)
		enough = enough and have >= need.count
		if def then
			Look.tile(sheet, at, below, slot, slot, s, {
				picture = need.id,
				sort = LootRoll.sort(def),
				name = def.short,
				fade = if have >= need.count then nil else 0.35,
			})
		end
		Look.words(sheet, at, below + slot + px(3), slot, s, `{have}/{need.count}`, {
			size = Look.small,
			bold = true,
			align = "middle",
			colour = if have >= need.count then Look.good else Look.bad,
		})
		at += slot + px(12)
	end
	local rightW = x + w - pad - at
	Look.words(sheet, at, below - px(2), rightW, s, `{Sheet.number(step.marks)} Marks`, {
		size = 30,
		bold = true,
		align = "right",
		colour = if money then Look.text else Look.bad,
	})
	Look.words(sheet, at, below + px(34), rightW, s, `Takes {Page.time(step.time)}`, {
		size = Look.small,
		align = "right",
		colour = Look.dim,
	})
	Look.button(sheet, buttonX, buttonY, buttonW, buttonH, s, {
		text = if level == 0 then "Build" else "Upgrade",
		main = true,
		middle = true,
		action = if enough and Hideout.blocked(state, id, view.who) == nil
			then { name = "build", arg = id }
			else nil,
	})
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
	Look.surface(sheet, x, y, w, h)
	local size, middle = h - px(8), y + h // 2
	Rows.thing(sheet, area, x + px(4), y + px(4), size, gives.id, gives.count)
	local side = px(116)
	local tx, bx = x + px(4) + size + px(12), x + w - side - px(8)
	-- What goes in: small tiles with how many of them you have.
	local has, small, step = true, math.min(size, px(54)), px(112)
	local nx = bx - step * #recipe.needs
	local textW = nx - px(8) - tx
	for _, need in recipe.needs do
		local have = Deals.has(stash, need.id)
		has = has and have >= need.count
		Rows.thing(sheet, area, nx, middle - small // 2, small, need.id)
		Look.words(
			sheet,
			nx + small + px(7),
			middle - px(13),
			step - small - px(9),
			s,
			`{have}/{need.count}`,
			{
				size = Look.small,
				bold = true,
				colour = if not open then Look.dim elseif have >= need.count then Look.good else Look.bad,
			}
		)
		nx += step
	end
	-- Under each other, or next to each other when there are many to make.
	local tight = h < px(60)
	local takes = Page.time(Hideout.time(state, recipe))
	local nameW = if tight then textW - Look.width(takes, Look.small, s) - px(14) else textW
	local _, letters = Look.name(string.gsub(Rows.name(gives.id), " ", "_"), nameW, Look.body * s)
	Look.words(sheet, tx, middle - px(if tight then 15 else 28), nameW, s, Rows.name(gives.id), {
		size = letters / s,
		bold = true,
		colour = if open then Look.text else Look.dim,
	})
	Look.words(sheet, tx, middle + px(if tight then -13 else 1), textW, s, takes, {
		size = Look.small,
		align = if tight then "right" else "left",
		colour = Look.dim,
	})
	Look.button(sheet, bx, middle - px(22), side, px(44), s, {
		text = if open then "Make" else `Level {recipe.level}`,
		middle = true,
		quiet = not open,
		size = if open then nil else Look.small,
		action = if open and has and not busy then { name = "make", arg = recipe.id } else nil,
	})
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
	y = Look.heading(sheet, x, y + px(10), w, area.s, "Make things")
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
	local gap = px(6)
	local h = math.min(px(74), (area.bottom - y + gap) // #recipes - gap)
	for i, recipe in recipes do
		card(sheet, area, state, stash, recipe, x, y + (i - 1) * (h + gap), w, h, busy)
	end
end

-- A text in as many lines as it needs.
local function lines(text: string, w: number, size: number, s: number): { string }
	local list, line = {}, ""
	for word in string.gmatch(text, "%S+") do
		local longer = if line == "" then word else `{line} {word}`
		if Look.width(longer, size, s) > w and line ~= "" then
			table.insert(list, line)
			longer = word
		end
		line = longer
	end
	table.insert(list, line)
	return list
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
	Sheet.box(sheet, list - pad, 0, view.width - list + pad, view.height, Look.back, 0.07)
	Sheet.box(sheet, list - pad, 0, 1, view.height, Look.line)
	index(sheet, view, state, area, list, id)
	local y = area.y
	local level = Hideout.level(state, id)
	local note = if level > 0 then `Level {level} of {#room.steps}` else "Not built"
	y = Look.heading(sheet, x, y, w, s, room.name, note)
	for _, line in lines(room.about, w, Look.small, s) do
		y = Look.words(sheet, x, y, w, s, line, { size = Look.small, colour = Look.dim })
	end
	y = upgrade(sheet, area, view, id, state, stash, x, y + px(10), w) + px(GAP)
	local look: ExtrasLayout.State = {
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
	Look.button(sheet, x, area.bottom - px(56), px(250), px(56), area.s, {
		text = text,
		middle = true,
		main = true,
		action = { name = action, arg = "" },
	})
end

-- What the keys do while you walk. The mouse turns your head, so there are no
-- tabs to click.
local function walkKeys(view: View): { Look.Key }
	if view.device == "pad" then
		return if view.armed
			then {
				{ key = "X", text = "Reload" },
				{ key = "Left", text = "Fire mode" },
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
			{ key = "Backspace", text = "Look from above" },
		}
		else {
			{ key = "W A S D", text = "Walk" },
			{ key = "Shift", text = "Run" },
			{ key = "Backspace", text = "Look from above" },
		}
end

function HideoutLayout.solve(view: View): Sheet.Sheet
	local state, stash = view.state, view.stash
	local sheet: Sheet.Sheet = {}
	local width, height = view.width, view.height
	local s = math.min(width / 1920, height / 1080)
	local function px(length: number): number
		return math.floor(length * s + 0.5)
	end
	local area: Page.Area = {
		x = math.floor((width - 1920 * s) / 2) + px(Look.EDGE),
		y = px(Look.NAV + 22),
		w = px(1920 - Look.EDGE * 2),
		bottom = height - px(Look.NAV + 20),
		s = s,
		px = px,
	}
	local use = view.use or "[F]"
	local keys: { Look.Key } = {}
	if state == nil or stash == nil then
		Sheet.box(sheet, 0, 0, width, height, Look.back)
		Look.words(sheet, area.x, area.y, area.w, s, "Loading", { colour = Look.dim })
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
			Look.prompt(sheet, width / 2, math.floor(height * 0.84), s, `[F]  {view.offer}`)
		elseif near then
			local y = math.floor(height * 0.6)
			Look.prompt(sheet, width / 2, y, s, `[F]  {near.name}`)
			local text, ready = status(state, near, view.now)
			if text ~= "" then
				Look.prompt(sheet, width / 2, y + px(44), s, text, if ready then Look.amber else Look.text)
			end
		end
		local list = walkKeys(view)
		local wide = 0
		for _, key in list do
			wide += Look.width(key.key .. key.text, Look.small, s) + px(52)
		end
		local high = px(Look.NAV)
		Look.shade(sheet, width - wide - px(Look.EDGE), height - high, wide, high - px(8), "right")
		Look.keys(sheet, width - px(Look.EDGE), height - high - px(4), high, s, list)
		return sheet
	else
		labels(sheet, view, state, area)
		overview(sheet, view, state, area)
		if view.device ~= "touch" then -- a phone has no stick to walk with
			button(sheet, area, area.x, "Walk around", "walk")
		end
	end
	local marks = if stash then `{Sheet.number(Deals.has(stash, "marks"))} Marks` else nil
	Look.top(sheet, width, s, "Hideout", marks)
	-- News in the middle of the bar, the newest only.
	local news = view.news[#view.news]
	if news then
		Look.words(
			sheet,
			width // 2 - px(400),
			px(16),
			px(800),
			s,
			news,
			{ align = "middle", colour = Look.amber }
		)
	elseif #keys > 0 then
		Look.keys(sheet, width // 2 + px(120), 0, px(Look.NAV), s, keys)
	end
	Look.nav(sheet, width, height, s, "hideout", view.notes)
	return sheet
end

return HideoutLayout
