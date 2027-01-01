--!strict
-- What lies over the 3D hideout (client/HideoutPlace), which fills the page: a
-- row with a tile for every room along the bottom, a small mark where it is, a
-- key when walking, and on the right the panel of the room you use.
local Deals = require("../Traders/Deals")
local Early = require("../Progress/Early")
local Errand = require("../Traders/Errand")
local Hideout = require("../Hideout")
local ExtrasLayout = require("./ExtrasLayout")
local Items = require("../Items")
local LootRoll = require("../Inventory/LootRoll")
local Look = require("../Menu/Look")
local Page = require("../Menu/Page")
local Place = require("./Place")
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
	errands: { [string]: Errand.Plan }?, -- what is missing and sold, by "room/<id>" and "make/<id>"
	page: number?, -- of the things from the stash
	room: string?, -- its panel is open
	walking: boolean?,
	device: string?, -- "mouse", "touch" or "pad"
	near: string?, -- the room you can use from where you walk
	offer: string?, -- what the key does on the range
	armed: boolean?, -- with a gun in the hands
	has: { lamps: boolean, light: boolean, tubes: boolean }?, -- what can be switched on at the range
	tried: boolean?, -- they came from the gunsmith to try a gun
	spots: { [string]: { x: number, y: number } }?, -- where rooms are on the screen
	pointed: string?, -- the room under the mouse, or whose tile is
	news: { string },
}

local HideoutLayout = {}

-- What a click on "Buy" brings, when somebody sells it. Short: only some of it.
local function errand(view: View, id: string): (Errand.Plan?, boolean)
	local plan = if view.errands then view.errands[id] else nil
	if plan == nil or plan.sold == 0 or view.stash == nil then
		return nil, false
	end
	return plan, Deals.has(view.stash, "marks") >= plan.price
end

local GAP, PAD = Rows.GAP, Rows.PAD
local CARD = 60 -- how high a thing to make is, at least
local PANEL = 780 -- how wide a room's panel is
local TILE = { w = 100, h = 108, gap = 6, name = 28 } -- of a room, at most
local CHIP = 34 -- how high the name of a room is, where the room is
local GOAL = 470 -- how wide the card with the next room is
local ABOVE = 14 -- free space over the row

-- What a room is called on its tile, and a thing that says what it is.
local TILES: { [string]: { name: string, like: string } } = {
	stash = { name = "Stash", like = "case_items" },
	generator = { name = "Generator", like = "electric_motor" },
	workbench = { name = "Workbench", like = "wrench_adjust" },
	medical = { name = "Medical", like = "medkit_field" },
	water = { name = "Water", like = "water_bottle" },
	server = { name = "Servers", like = "circuit_board" },
	door = { name = "Door", like = "key_depot_desk" },
	light = { name = "Lights", like = "hp_light_surge" },
	vents = { name = "Air shafts", like = "gas_analyser" },
	heat = { name = "Stove", like = "brass_lighter" },
	washroom = { name = "Washroom", like = "gauze_clotweave" },
	kitchen = { name = "Kitchen", like = "stew_can" },
	rest = { name = "Bunks", like = "coffee_can" },
	intel = { name = "Map table", like = "pocket_compass" },
	range = { name = "Range", like = "ammobox_9mm" },
	library = { name = "Books", like = "dispatcher_log" },
	filter = { name = "Scrubber", like = "face_grimwald_gp5" },
	still = { name = "Fuel still", like = "fuel_canister" },
	runner = { name = "Runner", like = "field_radio" },
	solar = { name = "Panels", like = "car_battery" },
	wall = { name = "Tunnel", like = "melee_ram30" },
	gym = { name = "Gym", like = "energy_voltra" },
	trophies = { name = "Trophies", like = "grey_star_medal" },
	guns = { name = "Gun wall", like = "vk47_bastion" },
	gear = { name = "Stands", like = "helmet_varrow_hc" },
	hatch = { name = "Hatch", like = "ferry_token" },
}
HideoutLayout.TILES = TILES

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
	if work and step then
		return 1 - (work - now) / math.max(1, step.time)
	elseif job then
		return Hideout.share(state, job, now)
	end
	return nil
end

-- Whether you have all it takes for the next level.
local function can(view: View, state: Hideout.State, id: string): boolean
	local step, stash = Hideout.next(state, id), view.stash
	if step == nil or stash == nil or Hideout.blocked(state, id, view.who) then
		return false
	end
	for _, need in step.goods do
		if Deals.has(stash, need.id) + Deals.carries(view.person, need.id) < need.count then
			return false
		end
	end
	return Deals.has(stash, "marks") + Deals.carries(view.person, "marks") >= step.marks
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

-- Whether anybody knows of a room yet: some lie behind a wall.
local function known(state: Hideout.State, id: string): boolean
	return Place.known(id, state.rooms)
end

type Chip = { room: Hideout.Room, x: number, y: number, w: number, h: number, what: Going?, level: number }

-- Where each room's picture and name go: at its own place, or right under or over
-- another one that is there already.
local function chips(view: View, state: Hideout.State, area: Page.Area): { Chip }
	local s, px = area.s, area.px
	local list: { Chip } = {}
	local spots: { [string]: { x: number, y: number } } = view.spots or {}
	for _, room in Hideout.list do
		local spot = spots[room.id]
		if spot == nil or spot.y > area.bottom or spot.y < area.y then
			continue
		end
		local h = px(CHIP)
		local level, what = Hideout.level(state, room.id), going(view, state, room.id)
		-- A name for what is there or can be: with all of them one sees no floor any more.
		local named = level > 0 or what ~= nil
		local w = if named then h + math.ceil(Look.width(TILES[room.id].name, Look.small, s)) + px(18) else h
		local x = math.floor(math.clamp(spot.x - w / 2, 0, view.width - w))
		local y = math.floor(spot.y - h / 2)
		local function free(at: number): boolean
			for _, each in list do
				if x < each.x + each.w and each.x < x + w and at < each.y + each.h and each.y < at + h then
					return false
				end
			end
			return true
		end
		for i = 0, 6 do
			local by = (i + 1) // 2 * (if i % 2 == 1 then 1 else -1) * (h + px(3))
			if free(y + by) then
				y += by
				break
			end
		end
		table.insert(list, { room = room, x = x, y = y, w = w, h = h, what = what, level = level })
	end
	return list
end

-- The room's own picture where it is, its name once it is there or can be, with the colour of what goes on
-- there under it, and more about the one the mouse is on.
local function marks(sheet: Sheet.Sheet, view: View, state: Hideout.State, area: Page.Area)
	local s, px = area.s, area.px
	local spots: { [string]: { x: number, y: number } } = view.spots or {}
	local named = false -- the one under the pointer says its name already
	for _, chip in chips(view, state, area) do
		named = named or chip.room.id == view.pointed and chip.w > chip.h
		local x, y, w, h, what = chip.x, chip.y, chip.w, chip.h, chip.what
		local built = chip.level > 0
		local on = view.pointed == chip.room.id
		table.insert(
			sheet,
			{
				x = x,
				y = y,
				w = w,
				h = h,
				fill = Look.back,
				fade = if built or on then 0.1 else 0.18,
				line = if on then Look.bone elseif what then COLOURS[what] else Look.line,
				over = Look.line,
				action = { name = "room", arg = chip.room.id },
			} :: Sheet.Element
		)
		table.insert(
			sheet,
			{
				x = x,
				y = y,
				w = h,
				h = h,
				picture = TILES[chip.room.id].like,
				pad = 0.1,
				fade = if built then 0 else 0.35,
			} :: Sheet.Element
		)
		if w > h then
			Page.word(sheet, x + h + px(6), y, w - h - px(6), h, s, TILES[chip.room.id].name, {
				size = Look.small,
				bold = built,
				colour = if built or on then Look.text else Look.dim,
			})
		end
		if what then
			Sheet.box(sheet, x, y + h - px(4), w, px(4), COLOURS[what])
		end
	end
	local room = if view.pointed and not named then Hideout.room(view.pointed) else nil
	local spot = room and spots[room.id]
	if room and spot then
		local level = Hideout.level(state, room.id)
		local text = if level > 0 then `{room.name}, level {level}` else `{room.name}, not built`
		local w, h = Look.width(text, Look.body, s) + px(32), px(42)
		table.insert(
			sheet,
			{
				x = math.floor(math.clamp(spot.x - w / 2, area.x, area.x + area.w - w)),
				y = math.floor(math.max(area.y, spot.y - h - px(18))),
				w = w,
				h = h,
				fill = Look.back,
				fade = 0.1,
				line = Look.bone,
				text = text,
				look = true,
				size = Look.body * s,
				bold = true,
				colour = Look.text,
				align = "middle",
			} :: Sheet.Element
		)
	end
end

-- All rooms along the bottom, one click away. Returns where they begin.
local function row(sheet: Sheet.Sheet, view: View, state: Hideout.State, area: Page.Area): number
	local s, px = area.s, area.px
	local rooms: { Hideout.Room } = {}
	for _, room in Hideout.list do
		if known(state, room.id) then
			table.insert(rooms, room)
		end
	end
	local gap, h, foot = px(TILE.gap), px(TILE.h), px(TILE.name)
	local step = math.min(px(TILE.w) + gap, (area.w + gap) / #rooms)
	local left = area.x + (area.w + gap - step * #rooms) / 2
	local y = area.bottom - h
	-- The place goes on behind it, only darker.
	table.insert(
		sheet,
		{
			x = 0,
			y = y - px(90),
			w = view.width,
			h = px(90),
			fill = Look.back,
			fade = 0.25,
			fades = "up",
		} :: Sheet.Element
	)
	Sheet.box(sheet, 0, y, view.width, view.height - y, Look.back, 0.25)
	for i, room in rooms do
		local x = math.floor(left + (i - 1) * step)
		local w = math.floor(left + i * step) - gap - x
		local on, over = room.id == view.room, room.id == view.pointed
		local level, what = Hideout.level(state, room.id), going(view, state, room.id)
		local tile = TILES[room.id]
		table.insert(
			sheet,
			{
				x = x,
				y = y,
				w = w,
				h = h,
				fill = if on or over then Look.line else Look.panel,
				fade = if on or over then 0.2 else 0.1,
				line = if on then Look.bone else Look.line,
				over = Look.line,
				action = if on then nil else { name = "room", arg = room.id },
			} :: Sheet.Element
		)
		table.insert(
			sheet,
			{
				x = x,
				y = y + px(12),
				w = w,
				h = h - foot - px(14),
				picture = tile.like,
				pad = 0.12,
				fade = if level > 0 then 0 else 0.5,
			} :: Sheet.Element
		)
		if on then
			Sheet.box(sheet, x, y + h - foot, w, foot, Look.bone)
		end
		local _, letters = Look.name(string.gsub(tile.name, " ", "_"), w - 2, 19 * s)
		table.insert(
			sheet,
			{
				x = x,
				y = y + h - foot,
				w = w,
				h = foot,
				text = tile.name,
				look = true,
				flat = on,
				size = letters,
				bold = on,
				align = "middle",
				colour = if on then Look.ink elseif level > 0 then Look.text else Look.dim,
			} :: Sheet.Element
		)
		if level > 0 then
			Look.words(sheet, x + px(7), y + px(3), w, s, tostring(level), { size = Look.small, bold = true })
		end
		if what == "ready" or what == "can" then
			local size = px(14)
			Sheet.box(sheet, x + w - size - px(6), y + px(7), size, size, COLOURS[what])
		end
		local share = progress(state, room.id, view.now)
		if share and what == "work" then
			Rows.foot(sheet, area, x, y + h - foot, w, share)
		end
	end
	return y
end

local WORDS: { { what: Going, text: string } } = {
	{ what = "ready", text = "ready" },
	{ what = "work", text = "at work" },
	{ what = "can", text = "can be built" },
}

-- What the marks mean, with how many there are, and how far all of it is.
local function legend(sheet: Sheet.Sheet, view: View, state: Hideout.State, area: Page.Area, y: number)
	local s, px = area.s, area.px
	local counts, built, most = { ready = 0, work = 0, can = 0 }, 0, 0
	for _, room in Hideout.list do
		built += Hideout.level(state, room.id)
		most += #room.steps
		local what = if known(state, room.id) then going(view, state, room.id) else nil
		if what then
			counts[what] += 1
		end
	end
	local x, dot = area.x, px(14)
	for _, word in WORDS do
		local count = counts[word.what]
		if count > 0 then
			Sheet.box(sheet, x, y + px(8), dot, dot, COLOURS[word.what])
			local text = `{count} {word.text}`
			local w = Look.width(text, Look.small, s) + px(20)
			Look.words(sheet, x + dot + px(9), y + px(2), w, s, text, { size = Look.small })
			x += dot + px(9) + w + px(14)
		end
	end
	local w = px(400)
	Look.words(sheet, area.x + area.w - w, y + px(2), w, s, `{built} of {most} levels built`, {
		size = Look.small,
		align = "right",
	})
end

-- For somebody new: which room is the next one, and what it still takes.
local function goal(
	sheet: Sheet.Sheet,
	view: View,
	state: Hideout.State,
	stash: Items.Item,
	area: Page.Area,
	y: number
)
	local next = Early.goal(state, stash, view.who)
	if next == nil then
		return
	end
	local s, px = area.s, area.px
	local w, h, side = px(GOAL), px(112), px(84)
	local left = area.x + area.w - w -- over the corner where nothing is built
	table.insert(
		sheet,
		{
			x = left,
			y = y,
			w = w,
			h = h,
			fill = Look.back,
			fade = 0.1,
			line = Look.line,
			over = Look.line,
			action = { name = "room", arg = next.id },
		} :: Sheet.Element
	)
	local picture = { x = left + px(8), y = y + px(14), w = side, h = side, picture = TILES[next.id].like }
	table.insert(sheet, picture :: Sheet.Element)
	local x, wide = left + side + px(24), w - side - px(36)
	local has = #next.lacks == 0
	Look.words(sheet, x, y + px(8), wide, s, if next.first then "Build this first" else "Build this next", {
		size = Look.small,
		colour = Look.dim,
	})
	Look.words(sheet, x, y + px(32), wide, s, next.name, { size = Look.head, bold = true })
	local text = if has then "You have all it takes" else `Still missing: {table.concat(next.lacks, ", ")}`
	Page.fit(sheet, x, y + px(70), wide, px(28), s, text, {
		size = Look.small,
		colour = if has then Look.good else Look.amber,
	})
end

-- Power and fuel, in the strip at the top. A click goes to the generator.
local function power(sheet: Sheet.Sheet, state: Hideout.State, area: Page.Area)
	local s, px = area.s, area.px
	local on = state.power.on and state.power.left > 0
	local first = if on then "Power on" else "Power off"
	local second = if state.power.left > 0
		then `Fuel for {Page.time(Hideout.lasts(state))}`
		elseif Hideout.level(state, "generator") > 0 then "No fuel"
		else "No generator yet"
	local x, h = area.x + px(170), px(Look.NAV)
	local firstW = Look.width(first, Look.body, s) + px(16)
	local secondW = Look.width(second, Look.small, s) + px(6)
	local pad, dot = px(14), px(12)
	table.insert(
		sheet,
		{
			x = x,
			y = px(8),
			w = pad + dot + px(10) + firstW + secondW,
			h = h - px(16),
			fill = Look.cell,
			fade = 0.08,
			over = Look.line,
			action = { name = "room", arg = "generator" },
		} :: Sheet.Element
	)
	Sheet.box(sheet, x + pad, (h - dot) // 2, dot, dot, if on then Look.good else Look.bad)
	x += pad + dot + px(10)
	Page.word(sheet, x, 0, firstW, h, s, first, { bold = true })
	Page.word(sheet, x + firstW, 0, secondW, h, s, second, { size = Look.small, colour = Look.dim })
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
	-- What you notice of it, in a raid or here.
	local does = Hideout.words(id, level + 1)
	local more = if #does > 0 then px(26) else 0
	local h = px(if ready then 132 else 216) + more + math.ceil(#asks / 2) * askRow
	Look.surface(sheet, x, y, w, h)
	local title = if level == 0 then "Build it" else `Level {level + 1}`
	local titleW = Look.width(title, Look.head, s) + px(18)
	Look.words(sheet, x + pad, y + px(12), titleW, s, title, { size = Look.head, bold = true })
	Look.words(sheet, x + pad + titleW, y + px(14), inner - titleW, s, step.gives, {
		size = if string.len(step.gives) > 48 then Look.small else Look.body,
		colour = Look.dim,
	})
	if #does > 0 then
		Page.fit(sheet, x + pad, y + px(44), inner, px(26), s, table.concat(does, "  ·  "), {
			size = Look.small,
			colour = Look.good,
		})
	end
	-- What has to be there first. A click on a station goes there.
	local each = (inner + px(10)) // 2
	for i, ask in asks do
		local ax = x + pad + (i - 1) % 2 * each
		local ay = y + px(54) + more + (i - 1) // 2 * askRow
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
	local short = step.marks - Deals.has(stash, "marks") - Deals.carries(view.person, "marks")
	local money = short <= 0
	local enough, lacks = money, if money then 0 else 1
	local why = if money then "" else `{Sheet.number(short)} Marks short`
	local slot = px(104)
	local wanted = if view.errands then view.errands[`room/{id}`] else nil
	local at, below = x + pad, y + h - pad - slot - px(28)
	for _, need in step.goods do
		local stored = Deals.has(stash, need.id)
		-- What you just brought home counts from your bags too.
		local carried = if stored < need.count then Deals.carries(view.person, need.id) else 0
		local have = stored + carried
		local def = Items.get(need.id)
		if have < need.count then
			enough, lacks = false, lacks + 1
			why = `{if def then def.short else "Something"} missing`
		end
		if def then
			Look.tile(sheet, at, below, slot, slot, s, {
				picture = need.id,
				sort = LootRoll.sort(def),
				name = def.short,
				fade = if have >= need.count then nil else 0.35,
			})
			local where = if wanted and have < need.count then wanted.where[need.id] else nil
			where = if carried > 0 then `{math.min(carried, need.count - stored)} on you` else where
			if where then
				-- Where it is from, over its faded picture.
				local lines = Look.lines(where, slot - px(10), Look.small, s)
				local row = px(20)
				local strip = #lines * row + px(8)
				Sheet.box(sheet, at + 1, below + slot - strip, slot - 2, strip - 1, Look.back, 0.35)
				for i, line in lines do
					local ly = below + slot - px(5) - (#lines - i + 1) * row
					Look.words(sheet, at + px(6), ly, slot - px(8), s, line, {
						size = Look.small,
						bold = carried > 0,
						colour = if carried > 0 then Look.amber else nil,
					})
				end
			end
			Look.lookup(sheet, at, below, slot, slot, need.id)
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
	-- A button that can't be pressed says why.
	local free = Hideout.blocked(state, id, view.who) == nil
	for _, ask in asks do
		if not ask.met then
			lacks += 1
			why = `Needs {ask.text}`
		end
	end
	why = if state.jobs[id] then "In use right now" elseif lacks > 1 then `{lacks} things missing` else why
	local can = enough and free
	local plan, rich = errand(view, `room/{id}`)
	if plan and free and not enough then
		-- All the rest is there: what is missing and sold can be had at once.
		Look.button(sheet, buttonX - px(70), buttonY, buttonW + px(70), buttonH, s, {
			text = if plan.sold == plan.missing then "Buy the rest" else `Buy {plan.sold} of {plan.missing}`,
			note = Sheet.number(plan.price),
			noteSize = Look.body,
			noteColour = if rich then Look.text else Look.bad,
			action = if rich then { name = "errand", arg = `room/{id}` } else nil,
		})
		return y + h
	end
	Look.button(sheet, buttonX, buttonY, buttonW, buttonH, s, {
		text = if not can then why elseif level == 0 then "Build" else "Upgrade",
		size = if can then nil else Look.small,
		main = true,
		middle = true,
		action = if can then { name = "build", arg = id } else nil,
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
	busy: boolean,
	view: View
)
	local s, px = area.s, area.px
	local open = Hideout.level(state, recipe.room) >= recipe.level
	local gives = recipe.gives
	Look.surface(sheet, x, y, w, h)
	local size, middle = h - px(8), y + h // 2
	Rows.thing(sheet, area, x + px(4), y + px(4), size, gives.id, gives.count)
	Look.lookup(sheet, x + px(4), y + px(4), size, size, gives.id)
	local side = px(116)
	local tx, bx = x + px(4) + size + px(12), x + w - side - px(8)
	-- What goes in: small tiles with how many of them you have.
	local has, small, step = true, math.min(size, px(54)), px(112)
	local nx = bx - step * #recipe.needs
	local textW = nx - px(8) - tx
	for _, need in recipe.needs do
		local stored = Deals.has(stash, need.id)
		local have = stored + Deals.carries(view.person, need.id)
		has = has and have >= need.count
		Rows.thing(sheet, area, nx, middle - small // 2, small, need.id)
		Look.lookup(sheet, nx, middle - small // 2, small, small, need.id)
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
				-- Amber: some of it comes out of what you carry.
				colour = if not open
					then Look.dim
					elseif have < need.count then Look.bad
					elseif stored < need.count then Look.amber
					else Look.good,
			}
		)
		nx += step
	end
	local takes = Page.time(Hideout.time(state, recipe))
	local _, letters = Look.name(string.gsub(Items.name(gives.id), " ", "_"), textW, Look.body * s)
	Look.words(sheet, tx, middle - px(28), textW, s, Items.name(gives.id), {
		size = letters / s,
		bold = true,
		colour = if open then Look.text else Look.dim,
	})
	Look.words(sheet, tx, middle + px(1), textW, s, takes, {
		size = Look.small,
		colour = Look.dim,
	})
	local plan, rich = errand(view, `make/{recipe.id}`)
	if plan and open and not has and plan.sold == plan.missing then
		Look.button(sheet, bx, middle - px(22), side, px(44), s, {
			text = "Buy",
			size = Look.small,
			note = Sheet.number(plan.price),
			noteColour = if rich then Look.text else Look.bad,
			action = if rich then { name = "errand", arg = `make/{recipe.id}` } else nil,
		})
		return
	end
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
	local recipes = Hideout.makes(id)
	if #recipes == 0 then
		return
	end
	local px = area.px
	local title = y + px(4)
	y = Look.heading(sheet, x, title, w, area.s, "Make things")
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
	-- As many as can be read; a button turns to the rest.
	local gap = px(6)
	local fit = math.max(1, (area.bottom - y + gap) // (px(CARD) + gap))
	local pages = math.ceil(#recipes / fit)
	local first = (view.page or 0) % pages * fit
	if pages > 1 then
		local wide = px(130)
		Look.button(sheet, x + w - wide, title - px(4), wide, px(36), area.s, {
			text = "More",
			middle = true,
			size = Look.small,
			action = { name = "more", arg = "" },
		})
		local text = `{first // fit + 1} of {pages}`
		Look.words(sheet, x, title + px(2), w - wide - px(14), area.s, text, {
			size = Look.small,
			align = "right",
			colour = Look.dim,
		})
	end
	local h = math.min(px(74), (area.bottom - y + gap) // math.min(fit, #recipes) - gap)
	for i = first + 1, math.min(first + fit, #recipes) do
		card(sheet, area, state, stash, recipes[i], x, y + (i - 1 - first) * (h + gap), w, h, busy, view)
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
	local pad = px(22)
	Sheet.box(sheet, x - pad, 0, view.width - x + pad, area.bottom + px(ABOVE), Look.back, 0.07)
	Sheet.box(sheet, x - pad, 0, 1, area.bottom + px(ABOVE), Look.line)
	local y = area.y
	local level = Hideout.level(state, id)
	Look.words(sheet, x, y, w, s, room.name, { size = 34, bold = true })
	y = Look.words(sheet, x, y, w, s, if level > 0 then `Level {level} of {#room.steps}` else "Not built", {
		size = 34,
		align = "right",
		colour = Look.dim,
	})
	-- Letters take less room than the guess in Look.width.
	for _, line in Look.lines(room.about, w * 1.15, Look.small, s) do
		y = Look.words(sheet, x, y, w, s, line, { size = Look.small, colour = Look.dim })
	end
	if level > 0 then
		y += px(8)
		Look.words(sheet, x, y, px(60), s, "Now", { bold = true })
		y = Look.words(sheet, x + px(60), y, w - px(60), s, room.steps[level].gives)
		local does = Hideout.words(id, level)
		if #does > 0 then
			y = Look.words(sheet, x + px(60), y, w - px(60), s, table.concat(does, "  ·  "), {
				size = Look.small,
				colour = Look.good,
			})
		end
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
		local stored = Deals.has(stash, Hideout.FUEL)
		local cans = stored + Deals.carries(view.person, Hideout.FUEL)
		Rows.line(sheet, area, x, y, w, {
			picture = Hideout.FUEL,
			text = `{Items.name(Hideout.FUEL)}, {cans} {if cans > stored
				then "with what you carry"
				else "in your stash"}`,
			button = "Fill up",
			action = if cans > 0 and Hideout.fits(state) then { name = "fuel", arg = id } else nil,
		})
	elseif room.makes and level > 0 then
		local makes = room.makes
		local count = math.floor(state.made[id] or 0)
		local off = if state.power.on then "" else ". The power is off"
		Rows.line(sheet, area, x, y, w, {
			picture = makes.id,
			text = `{Items.name(makes.id)}: {count} of {makes.most[level]}{off}`,
			button = "Take them out",
			action = if count > 0 then { name = "collect", arg = id } else nil,
		})
	else
		making(sheet, area, view, id, state, stash, x, y, w)
	end
end

local function button(sheet: Sheet.Sheet, area: Page.Area, text: string, action: string)
	local px = area.px
	Look.button(sheet, area.x, area.y, px(220), px(54), area.s, {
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
				{ key = "{ButtonX}", text = "Reload" },
				{ key = "{DPadLeft}", text = "Fire mode" },
				{ key = "{ButtonB}", text = "Put it down" },
			}
			else {
				{ key = "{ButtonL3}", text = "Walk, press to run" },
				{ key = "{ButtonR3}", text = "Look" },
				{ key = "{ButtonB}", text = "Look from above" },
			}
	end
	return if view.armed
		then {
			{ key = "[R]", text = "Reload" },
			{ key = "[B]", text = "Fire mode" },
			{ key = "[3]", text = "Put it down" },
			{ key = "Backspace", text = "Look from above" },
		}
		else {
			{ key = "[#W #A #S #D]", text = "Walk" },
			{ key = "[Shift]", text = "Run" },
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
	-- The place fills the page, so what lies over it goes to its edges too.
	local area: Page.Area = {
		x = px(Look.EDGE),
		y = px(Look.NAV + 22),
		w = width - px(Look.EDGE) * 2,
		bottom = height - px(Look.NAV + 20),
		s = s,
		px = px,
	}
	local keys: { Look.Key } = {}
	if state == nil or stash == nil then
		Sheet.box(sheet, 0, 0, width, height, Look.back)
		Look.words(sheet, area.x, area.y, area.w, s, "Loading", { colour = Look.dim })
	elseif view.room then
		area.bottom = row(sheet, view, state, area) - px(ABOVE)
		panel(sheet, view, view.room, state, stash, area)
		if view.walking then
			button(sheet, area, "Walk on", "walk")
			if view.device == "mouse" or view.device == nil then
				keys = { { key = "[F]", text = "Walk on" } }
			end
		else
			button(sheet, area, "From above", "above")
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
		local has = view.has
		if has and view.device ~= "pad" then
			for i, key in
				{
					if has.lamps then { key = "[L]", text = "Gun light" } else false,
					if has.light then { key = "[I]", text = "Helmet light" } else false,
					if has.tubes then { key = "[N]", text = "Night vision" } else false,
				} :: { any }
			do
				if key then
					table.insert(list, math.min(i, #list), key)
				end
			end
		end
		if view.tried then
			list[#list].text = "Back to the gunsmith"
		end
		local wide = 0
		for _, key in list do
			wide += Look.width(Look.named(key.key) .. key.text, Look.small, s) + px(52)
		end
		local high = px(Look.NAV)
		Look.shade(sheet, width - wide - px(Look.EDGE), height - high, wide, high - px(8), "right")
		Look.keys(sheet, width - px(Look.EDGE), height - high - px(4), high, s, list)
		return sheet
	else
		area.bottom = row(sheet, view, state, area) - px(ABOVE)
		legend(sheet, view, state, area, area.bottom - px(22))
		marks(sheet, view, state, area)
		if view.device ~= "touch" then -- a phone has no stick to walk with
			button(sheet, area, "Walk around", "walk")
		end
		local finished = #Hideout.finished(state, view.now)
		if finished > 0 then
			Look.button(sheet, area.x, area.y + area.px(66), area.px(220), area.px(54), area.s, {
				text = "Take it all out",
				note = if finished > 1 then `{finished}` else nil,
				middle = finished == 1,
				action = { name = "all", arg = "" },
			})
		end
		goal(sheet, view, state, stash, area, area.y)
	end
	local marks = if stash then `{Sheet.number(Deals.has(stash, "marks"))} Marks` else nil
	Look.top(sheet, width, s, "Hideout", marks, area.x)
	if state then
		power(sheet, state, area)
	end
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

-- The pictures on the tiles, by room.
function HideoutLayout.likes(): { [string]: string }
	local list: { [string]: string } = {}
	for room, tile in TILES do
		list[room] = tile.like
	end
	return list
end

return HideoutLayout
