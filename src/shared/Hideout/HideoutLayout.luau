--!strict
-- The hideout page: the rooms on the left, the one you picked on the right.
local Deals = require("../Traders/Deals")
local Hideout = require("../Hideout")
local Items = require("../Items")
local LootRoll = require("../Inventory/LootRoll")
local Page = require("../Menu/Page")
local Sheet = require("../Menu/Sheet")
local Style = require("../Menu/Style")

export type View = {
	width: number,
	height: number,
	now: number, -- Unix time
	state: Hideout.State?, -- as it is at this time, see Hideout.at
	stash: Items.Item?,
	room: string,
	news: { string },
}

local HideoutLayout = {}

local GAP = 8
local PAD = 16
local TILE = 54
local MAIN = { 92, 78, 46 } -- fill of the button that matters most

local function name(id: string): string
	local def = Items.get(id)
	return if def then def.name else id
end

local function many(count: number, id: string): string
	return if count > 1 then `{Sheet.number(count)} x {name(id)}` else name(id)
end

local function tile(sheet: Sheet.Sheet, x: number, y: number, size: number, id: string)
	local def = Items.get(id)
	if def then
		table.insert(
			sheet,
			{
				x = x,
				y = y,
				w = size,
				h = size,
				fill = Style.sorts[LootRoll.sort(def)],
				line = Style.line,
				picture = id,
			} :: Sheet.Element
		)
	end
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

local function list(
	sheet: Sheet.Sheet,
	view: View,
	state: Hideout.State,
	x: number,
	y: number,
	w: number,
	bottom: number
)
	local h = math.min(74, math.floor((bottom - y + GAP) / #Hideout.list) - GAP)
	for _, room in Hideout.list do
		local mine = room.id == view.room
		local text, ready = status(state, room, view.now)
		table.insert(
			sheet,
			{
				x = x,
				y = y,
				w = w,
				h = h,
				fill = if mine then Style.cell else Style.panel,
				line = if mine then Style.accent else nil,
				action = { name = "room", arg = room.id },
			} :: Sheet.Element
		)
		Sheet.text(sheet, x + PAD, y + h // 2 - 23, w - PAD * 2, room.name, {
			size = 17,
			bold = true,
			colour = if Hideout.level(state, room.id) > 0 then Style.text else Style.dim,
		})
		local level = Hideout.level(state, room.id)
		if level > 0 then
			Sheet.text(sheet, x + PAD, y + h // 2 - 21, w - PAD * 2, `Level {level}`, {
				size = 13,
				align = "right",
				colour = Style.dim,
			})
		end
		Sheet.text(sheet, x + PAD, y + h // 2 + 3, w - PAD * 2, text, {
			size = 13,
			colour = if ready then Style.good else Style.dim,
		})
		y += h + GAP
	end
end

-- The next level: what it brings, what it costs. Returns where it ends.
local function upgrade(
	sheet: Sheet.Sheet,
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
	local h = 146
	Sheet.box(sheet, x, y, w, h, Style.panel)
	local title = if level == 0 then "Build it" else `Level {level + 1}`
	Sheet.text(sheet, x + PAD, y + 12, w - PAD * 2, `{title}:  {step.gives}`, { size = 16, bold = true })
	local ready = state.work[view.room]
	local buttonX, buttonY = x + w - PAD - 190, y + h - PAD - 44
	if ready then
		local done = view.now >= ready
		Sheet.text(
			sheet,
			x + PAD,
			y + 48,
			w - PAD * 2,
			if done then "Everything is in place." else `Being built. Ready in {Page.time(ready - view.now)}.`,
			{ size = 14, colour = Style.dim }
		)
		Sheet.button(
			sheet,
			buttonX,
			buttonY,
			190,
			44,
			"Open",
			if done then { name = "finish", arg = view.room } else nil,
			{ size = 16, bold = true, fill = MAIN }
		)
		return y + h
	end
	local enough = Deals.has(stash, "marks") >= step.marks
	local at = x + PAD
	for _, need in step.goods do
		local have = Deals.has(stash, need.id)
		enough = enough and have >= need.count
		tile(sheet, at, y + 44, TILE, need.id)
		Sheet.text(sheet, at - 10, y + 44 + TILE + 6, TILE + 20, `{have} of {need.count}`, {
			size = 13,
			align = "middle",
			colour = if have >= need.count then Style.good else Style.bad,
		})
		at += TILE + 26
	end
	local rightW = x + w - PAD - at
	Sheet.text(sheet, at, y + 44, rightW, `{Sheet.number(step.marks)} Marks`, {
		size = 17,
		bold = true,
		align = "right",
		colour = if Deals.has(stash, "marks") >= step.marks then Style.text else Style.bad,
	})
	local blocked = Hideout.blocked(state, view.room)
	Sheet.text(sheet, at, y + 66, rightW, blocked or `Takes {Page.time(step.time)}`, {
		size = 13,
		align = "right",
		colour = if blocked then Style.bad else Style.dim,
	})
	Sheet.button(
		sheet,
		buttonX,
		buttonY,
		190,
		44,
		if level == 0 then "Build" else "Upgrade",
		if enough and blocked == nil then { name = "build", arg = view.room } else nil,
		{ size = 16, bold = true, fill = MAIN }
	)
	return y + h
end

-- One line with something to click at its end.
local function line(
	sheet: Sheet.Sheet,
	x: number,
	y: number,
	w: number,
	picture: string?,
	text: string,
	button: string,
	action: Sheet.Action?
): number
	Sheet.box(sheet, x, y, w, 60, Style.panel)
	local at = x + PAD
	if picture then
		tile(sheet, x + 8, y + 8, 44, picture)
		at = x + 66
	end
	Sheet.text(sheet, at, y + 20, x + w - at - 170, text, { size = 15 })
	Sheet.button(sheet, x + w - 158, y + 10, 150, 40, button, action, { size = 15, fill = MAIN })
	return y + 60 + GAP
end

local function making(
	sheet: Sheet.Sheet,
	view: View,
	state: Hideout.State,
	stash: Items.Item,
	x: number,
	y: number,
	w: number,
	bottom: number
)
	local recipes: { Hideout.Recipe } = {}
	for _, recipe in Hideout.recipes do
		if recipe.room == view.room then
			table.insert(recipes, recipe)
		end
	end
	local job = state.jobs[view.room]
	local running = if job then Hideout.recipe(job.recipe) else nil
	if job and running then
		local done = view.now >= job.ready
		y = line(
			sheet,
			x,
			y,
			w,
			running.gives.id,
			if done
				then `{many(running.gives.count, running.gives.id)}, finished`
				else `{many(running.gives.count, running.gives.id)}, ready in {Page.time(
					job.ready - view.now
				)}`,
			"Take it out",
			if done then { name = "collect", arg = view.room } else nil
		)
	end
	local level = Hideout.level(state, view.room)
	local busy = job ~= nil or state.work[view.room] ~= nil
	local columns = 2
	local cardW = math.floor((w - GAP * (columns - 1)) / columns)
	local rows = math.ceil(#recipes / columns)
	local h = math.clamp(math.floor((bottom - y + GAP) / math.max(1, rows)) - GAP, 54, 76)
	for i, recipe in recipes do
		local cx = x + (i - 1) % columns * (cardW + GAP)
		local cy = y + (i - 1) // columns * (h + GAP)
		local open = level >= recipe.level
		local has, needs = true, {}
		for _, need in recipe.needs do
			has = has and Deals.has(stash, need.id) >= need.count
			local def = Items.get(need.id)
			table.insert(needs, `{need.count} {if def then def.short else need.id}`)
		end
		Sheet.box(sheet, cx, cy, cardW, h, Style.panel)
		local size = h - 16
		tile(sheet, cx + 8, cy + 8, size, recipe.gives.id)
		local tx = cx + size + 18
		local tw = cx + cardW - 88 - tx
		Sheet.text(sheet, tx, cy + h // 2 - 23, tw, many(recipe.gives.count, recipe.gives.id), {
			size = 14,
			colour = if open then Style.text else Style.dim,
		})
		Sheet.text(sheet, tx, cy + h // 2 - 1, tw, table.concat(needs, " + "), {
			size = 12,
			colour = if not open then Style.dim elseif has then Style.good else Style.bad,
		})
		if open then
			Sheet.text(
				sheet,
				cx + cardW - 84,
				cy + h // 2 - 25,
				76,
				Page.time(Hideout.time(state, recipe)),
				{ size = 11, align = "middle", colour = Style.dim }
			)
			Sheet.button(
				sheet,
				cx + cardW - 80,
				cy + h // 2 - 6,
				72,
				28,
				"Make",
				if has and not busy then { name = "make", arg = recipe.id } else nil,
				{ size = 13 }
			)
		else
			Sheet.text(sheet, cx + cardW - 84, cy + h // 2 - 10, 76, `Level {recipe.level}`, {
				size = 13,
				align = "middle",
				colour = Style.dim,
			})
		end
	end
end

function HideoutLayout.solve(view: View): Sheet.Sheet
	local sheet, frame = Page.new(view.width, view.height, "Hideout", view.news)
	local state, stash = view.state, view.stash
	if state == nil or stash == nil then
		Page.loading(sheet, frame)
		return sheet
	end
	local listW = math.clamp(math.floor(frame.w * 0.27), 210, 310)
	list(sheet, view, state, frame.x, frame.y, listW, frame.bottom)
	local room = assert(Hideout.room(view.room), view.room)
	local x, w = frame.x + listW + 28, frame.w - listW - 28
	local y = frame.y
	Sheet.text(sheet, x, y, w, room.name, { size = 24, bold = true })
	Sheet.text(sheet, x, y + 4, w, `{Sheet.number(Deals.has(stash, "marks"))} Marks`, {
		size = 15,
		align = "right",
		colour = Style.dim,
	})
	Sheet.text(sheet, x, y + 34, w, room.about, { size = 14, colour = Style.dim })
	y = upgrade(sheet, view, state, stash, x, y + 66, w) + GAP
	local level = Hideout.level(state, room.id)
	if room.id == "generator" and level > 0 then
		local power = state.power
		y = line(
			sheet,
			x,
			y,
			w,
			nil,
			if power.left > 0 then `Fuel for {Page.time(power.left)}` else "The tank is empty",
			if power.on then "Switch off" else "Switch on",
			if power.left > 0 then { name = "switch", arg = room.id } else nil
		)
		local cans = Deals.has(stash, Hideout.FUEL)
		line(
			sheet,
			x,
			y,
			w,
			Hideout.FUEL,
			`{name(Hideout.FUEL)}, {cans} in your stash`,
			"Fill up",
			if cans > 0 and Hideout.fits(state) then { name = "fuel", arg = room.id } else nil
		)
	elseif room.makes and level > 0 then
		local makes = room.makes
		local count = math.floor(state.made[room.id] or 0)
		local off = if state.power.on then "" else ". The power is off"
		line(
			sheet,
			x,
			y,
			w,
			makes.id,
			`{name(makes.id)}: {count} of {makes.most[level]}{off}`,
			"Take them out",
			if count > 0 then { name = "collect", arg = room.id } else nil
		)
	else
		making(sheet, view, state, stash, x, y, w, frame.bottom)
	end
	return sheet
end

return HideoutLayout
