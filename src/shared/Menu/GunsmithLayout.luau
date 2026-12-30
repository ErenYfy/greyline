--!strict
-- The gun building screen: the gun fills the room, with a point on every part of
-- it. The mouse on one shows what it is, a click brings the parts for it in from
-- the right. Places with nothing on them only show after "Add a part". At the
-- foot stands what the gun does. Pure, so previews show the same.
local Gunsmith = require("../Gunsmith")
local Guns = require("../Guns")
local Inventory = require("../Inventory")
local ItemTypes = require("../Items/Types")
local GunLoad = require("../Inventory/GunLoad")
local Items = require("../Items")
local Look = require("./Look")
local Measure = require("../Gunsmith/Measure")
local Numbers = require("../Gunsmith/Numbers")
local Orders = require("../Progress/Orders")
local Page = require("./Page")
local QuestTypes = require("../Progress/QuestTypes")
local Sheet = require("./Sheet")
local Style = require("./Style")

type Item = ItemTypes.Item

export type Place = { holder: string, slot: string }
export type Turned = { yaw: number, pitch: number, near: number } -- degrees; near 1 fits the whole gun

export type Order = { task: QuestTypes.Task, name: string } -- the quest's name

export type Input = {
	width: number,
	height: number,
	gun: Item,
	owned: { [string]: number }, -- part id to how many are lying around
	place: Place?, -- the chosen place
	adding: boolean?, -- also show the places with nothing on them
	fits: { [string]: number }?, -- how many of your parts go on each free place
	over: Place?, -- the place the mouse is on
	hover: string?, -- part id under the mouse
	all: boolean, -- also show parts you don't have
	scroll: number,
	look: Turned,
	notice: string?,
	guns: number, -- how many there are to build on
	index: number, -- which one this is
	money: number?,
	notes: { [string]: string }?, -- pages where something waits
	orders: { Order }?, -- quests that ask for a gun built to measure
	side: number?, -- how far the list on the right is in, 0 to 1; without it as `place` and `adding` say
}

export type Output = {
	sheet: Sheet.Sheet,
	camera: CFrame, -- in the gun's space
	field: number, -- vertical field of view, degrees
	most: number, -- how far the list scrolls
}

local GunsmithLayout = {}

local FIELD = 24
local RIGHT = 540 -- the list on the right
local NAME = 78 -- where the gun's name stands
local ROOM = 142 -- where the room for the gun begins
local PANEL = 166 -- what the gun does
local COLUMNS = 4
local DOT = 16
local CARD, TALL = 236, 158 -- what the part under the mouse is
local ROW = 52 -- one free place in their list
local GAP = 18
local PART, STRIP = 178, 58 -- a part in the list, and the words under its picture

local NAMES: { [string]: string } = {
	barrel = "Barrel",
	bayonet = "Bayonet",
	bipod = "Bipod",
	bottom = "Rail below",
	buttpad = "Butt pad",
	charging = "Charge handle",
	cheek = "Cheek rest",
	clipon = "Front of scope",
	dot = "Small sight",
	dustcover = "Dust cover",
	extra = "Extra",
	foregrip = "Foregrip",
	frontsight = "Front sight",
	gasblock = "Gas block",
	gastube = "Gas tube",
	handguard = "Handguard",
	irons = "Iron sights",
	leaf = "Rear leaf",
	left = "Left rail",
	magazine = "Magazine",
	magnifier = "Magnifier",
	mount = "Mount",
	muzzle = "Muzzle",
	offset = "Offset mount",
	optic = "Sight",
	pistolgrip = "Pistol grip",
	rail = "Rail piece",
	rail_ext = "Rail",
	receiver = "Receiver",
	right = "Right rail",
	side = "Side rail",
	slide = "Slide",
	sling = "Sling",
	stock = "Stock",
	switch = "Switch",
	tactical = "Light or laser",
	top = "Top rail",
	tube = "Magazine tube",
}

local function name(slot: string): string
	return NAMES[slot] or slot
end

local function rounded(value: number, places: number): string
	return string.format(`%.{places}f`, value)
end

local MODES: { [string]: string } = { semi = "Single", auto = "Auto" }
local BY_HAND: { [string]: string } = { bolt = "Bolt", pump = "Pump" }

-- One line per thing a gun does. `good` is 1 when more is better, and without a
-- `share` there is nothing to measure. How hard it hits isn't here: that is up to the round.
export type Stat = { label: string, value: number, text: string, share: number?, good: number }

function GunsmithLayout.stats(item: Item): { Stat }
	local base = Guns.get(item.id)
	local gun = Gunsmith.gun(item) or base
	if gun == nil then
		return {}
	end
	local numbers = Measure.of(item) :: Measure.Numbers
	local rounds, group, speed = numbers.rounds, numbers.spread, numbers.speed
	local loud, weight = numbers.noise, numbers.weight
	local times = gun.reloadTime
	-- From empty to full where the rounds go in one by one.
	local magazine = item.parts and item.parts.magazine
	local reload = if gun.inside
		then times.open + times.round * gun.inside + times.close
		else times.loaded * GunLoad.heft(gun, magazine)
	local modes = {}
	for _, mode in gun.modes do
		table.insert(modes, MODES[mode])
	end
	local hand = BY_HAND[gun.action]
	local stats: { Stat } = {
		{
			label = "Recoil up",
			value = gun.recoil.climb,
			text = rounded(gun.recoil.climb * 100, 0),
			share = gun.recoil.climb / 1.6,
			good = -1,
		},
		{
			label = "Recoil sideways",
			value = gun.recoil.side,
			text = rounded(gun.recoil.side * 100, 0),
			share = gun.recoil.side / 0.65,
			good = -1,
		},
		{
			label = "Time to aim",
			value = gun.aimTime,
			text = `{rounded(gun.aimTime * 1000, 0)} ms`,
			share = gun.aimTime / 0.5,
			good = -1,
		},
		{
			label = "Spread at 100 m",
			value = group,
			text = `{rounded(group, 1)} cm`,
			share = group / 14,
			good = -1,
		},
		{
			label = "Bullet speed",
			value = speed,
			text = `{rounded(speed, 0)} m/s`,
			share = speed / 1100,
			good = 1,
		},
		{ label = "Noise", value = loud, text = `{rounded(loud, 0)} %`, share = loud / 130, good = -1 },
		{ label = "Weight", value = weight, text = `{rounded(weight, 2)} kg`, share = weight / 7, good = -1 },
		{ label = "Reload", value = reload, text = `{rounded(reload, 2)} s`, share = reload / 4, good = -1 },
		{ label = "Magazine", value = rounds, text = tostring(rounds), share = rounds / 60, good = 1 },
		{
			label = "Rounds a minute",
			value = gun.rpm,
			text = tostring(gun.rpm),
			share = gun.rpm / 1100,
			good = 1,
		},
		{ label = "Fires", value = 0, text = hand or table.concat(modes, ", "), good = 1 },
		{ label = "Ammo", value = 0, text = Items.caliber(gun.caliber), good = 1 },
	}
	return stats
end

local ON_IT = { gasblock = true, irons = true, frontsight = true } -- their marks float beside them
local EYES = Vector3.new(0, 0.09, 0) -- from the foot of a sight to its middle

-- Where a place's point is, in the gun's space: on what is there, not where it's mounted.
local function point(gun: Item, spots: { Gunsmith.Spot }, spot: Gunsmith.Spot): Vector3
	local at = spot.frame.Position
	local item, slot = spot.item, spot.slot
	if item and (slot.name == "handguard" or slot.name == "stock") then
		-- What goes on it says how far it reaches.
		local far, reach = at, 0
		for _, other in spots do
			local off = other.frame.Position - at
			if other.holder == item and off.Magnitude > reach then
				far, reach = other.frame.Position, off.Magnitude
			end
		end
		-- In the middle, on its own line.
		return Vector3.new(at.X, (at.Y * 3 + far.Y) / 4, (at.Z + far.Z) / 2)
	elseif item and slot.name == "optic" then
		return at + EYES
	end
	return if slot.mark and spot.holder == gun and not ON_IT[slot.name] then slot.mark else at
end

-- Is it this place?
local function is(spot: Gunsmith.Spot, place: Place?): boolean
	return place ~= nil and spot.holder.uid == place.holder and spot.slot.name == place.slot
end

-- The gun as it would be with this part in the chosen place.
local function with(gun: Item, place: Place, part: string): Item?
	local trial = Inventory.copy(gun)
	local new = Inventory.new(part, "@trial")
	local _, problem = Gunsmith.swap(trial, place.holder, place.slot, new)
	return if problem then nil else trial
end

-- How many of your parts would go on each free place now, by its path. Takes a
-- moment, so only ask when the gun or your parts have changed.
function GunsmithLayout.fits(gun: Item, owned: { [string]: number }): { [string]: number }
	local fits = {}
	for _, spot in Gunsmith.spots(gun) do
		if not spot.closed and spot.item == nil then
			local count = 0
			for id, have in owned do
				-- The quick question first.
				if Gunsmith.suits(gun.id, spot.slot, id) then
					local part = Inventory.new(id, "@trial")
					if Gunsmith.check(gun, spot.holder.uid, spot.slot.name, part) == nil then
						count += have
					end
				end
			end
			fits[spot.path] = count
		end
	end
	return fits
end

-- The two things a part changes most, in a few words.
local function effect(part: Gunsmith.Part): string
	local n = Numbers[part.id]
	type Word = { text: string, size: number }
	local words: { Word } = {}
	local function say(share: number?, what: string)
		if share and math.abs(share) >= 0.01 then
			local sign = if share > 0 then "+" else "-"
			table.insert(
				words,
				{ text = `{sign}{rounded(math.abs(share) * 100, 0)} % {what}`, size = math.abs(share) }
			)
		end
	end
	if n.zoom and n.zoom > 1 then
		table.insert(words, { text = if n.least then `{n.least}-{n.zoom}x` else `{n.zoom}x`, size = 9 })
	end
	if part.rounds then
		table.insert(words, { text = `{part.rounds} rounds`, size = 9 })
	end
	say(n.recoil, "recoil")
	say(n.loud, "noise")
	say(n.spread, "spread")
	say(n.speed, "speed")
	say((n.aim or 0) - (n.handling or 0) / 150, "aim time")
	table.sort(words, function(a: Word, b: Word)
		return a.size > b.size
	end)
	local text = {}
	for i = 1, math.min(2, #words) do
		-- There's room for two short ones or a long one.
		if i == 1 or #words[1].text + #words[2].text < 18 then
			table.insert(text, words[i].text)
		end
	end
	return if #text > 0 then table.concat(text, ", ") else `{rounded(n.kg, 2)} kg`
end

local function why(choice: Gunsmith.Choice): string
	local other = if choice.other then choice.other.name else "another part"
	if choice.problem == "blocked" or choice.problem == "covered" then
		return `Take off: {other}`
	elseif choice.problem == "needs" then
		return `First: {other}`
	elseif choice.problem == "caliber" then
		return "Take the magazine out"
	end
	return "Doesn't fit now"
end

-- A straight line from one point to another.
local function line(
	sheet: Sheet.Sheet,
	x1: number,
	y1: number,
	x2: number,
	y2: number,
	thick: number,
	colour: Style.Colour,
	fade: number?
)
	local length = math.sqrt((x2 - x1) ^ 2 + (y2 - y1) ^ 2) + thick / 2 -- so bends have no gaps
	table.insert(sheet, {
		x = (x1 + x2 - length) / 2,
		y = (y1 + y2 - thick) / 2,
		w = length,
		h = thick,
		fill = colour,
		fade = fade,
		turn = math.deg(math.atan2(y2 - y1, x2 - x1)),
	})
end

-- The camera that puts the whole gun in the free space in the middle.
local function frame(
	input: Input,
	scale: number,
	side: number
): (CFrame, { x: number, y: number, w: number, h: number })
	local area = {
		x = math.floor((input.width - 1920 * scale) / 2) + Look.EDGE * scale,
		y = ROOM * scale,
		w = (1920 - Look.EDGE * 2 - (RIGHT - Look.EDGE + GAP) * side) * scale,
		h = input.height - (ROOM + PANEL + 20 + Look.NAV) * scale,
	}
	local gun = Gunsmith.gun(input.gun) or Guns.get(input.gun.id)
	local front, back, top, low = -1.8, 1.1, 0.4, -0.65
	if gun then
		front, back = gun.rig.min.Z, gun.rig.max.Z
		top, low = gun.rig.max.Y, gun.rig.min.Y
	end
	local middle = Vector3.new(0, (top + low) / 2, (front + back) / 2)
	local tall = 2 * math.tan(math.rad(FIELD) / 2) -- of the picture, one stud away
	local wide = (back - front) / (area.w / input.height) / 0.97
	local high = (top - low) / (area.h / input.height) / 0.8
	local away = math.max(wide, high) / tall / input.look.near
	local turn = CFrame.Angles(0, math.rad(-90 + input.look.yaw), 0)
		* CFrame.Angles(math.rad(input.look.pitch), 0, 0)
	-- Moved aside so the gun is in the middle of the free space, not of the screen.
	local perPixel = tall * away / input.height
	local x = (area.x + area.w / 2 - input.width / 2) * perPixel
	local y = (area.y + area.h / 2 - input.height / 2) * perPixel
	return CFrame.new(middle) * turn * CFrame.new(-x, y, away), area
end

local function project(input: Input, camera: CFrame, point: Vector3): (number, number)
	local seen = camera:PointToObjectSpace(point)
	local scale = input.height / 2 / math.tan(math.rad(FIELD) / 2) / math.max(0.1, -seen.Z)
	return input.width / 2 + seen.X * scale, input.height / 2 - seen.Y * scale
end

-- Two places can lie on each other, seen from here. Their points move aside.
local function apart(points: { any }, least: number)
	for _ = 1, 12 do
		local done = true
		for i, a in points do
			for j = i + 1, #points do
				local b = points[j]
				local x, y = b.x - a.x, b.y - a.y
				local far = math.sqrt(x * x + y * y)
				if far < least - 0.5 then
					done = false
					local push = (least - far) / 2
					-- Along the gun when there is no other way to tell.
					x, y = if far > 0.01 then x / far else 1, if far > 0.01 then y / far else 0
					a.x, a.y = a.x - x * push, a.y - y * push
					b.x, b.y = b.x + x * push, b.y + y * push
				end
			end
		end
		if done then
			return
		end
	end
end

local function scaled(width: number, height: number): number
	return math.min(width / 1920, height / 1080)
end

-- Is the mouse on the list of parts?
function GunsmithLayout.inList(size: Vector2, mouse: Vector2): boolean
	local scale = scaled(size.X, size.Y)
	return mouse.X > size.X / 2 + (960 - RIGHT) * scale
end

function GunsmithLayout.solve(input: Input): Output
	local scale = scaled(input.width, input.height)
	local sheet: Sheet.Sheet = {}
	local function s(n: number): number
		return math.floor(n * scale + 0.5)
	end
	local gun = input.gun
	local def = Items.get(gun.id)
	local side = input.side or (if input.place or input.adding then 1 else 0)
	local camera, area = frame(input, scale, side)
	local spots = Gunsmith.spots(gun)
	local place = input.place
	local chosen: Gunsmith.Spot? = nil
	for _, spot in spots do
		if is(spot, place) and not spot.closed then
			chosen = spot
		end
	end

	local foot = input.height - s(Look.NAV)
	local bottom = foot - s(20)
	local x0 = math.floor((input.width - 1920 * scale) / 2) + s(Look.EDGE)
	local missing = Gunsmith.missing(gun)
	local warning = input.notice
	if warning == nil and #missing > 0 then
		warning = `Won't fire without: {string.lower(name(missing[1].name))}`
	end

	-- The light falls on the gun, not on what stands around it.
	for _, band in
		{
			{ 0, area.y, "down" },
			{ area.y + area.h, input.height - area.y - area.h, "up" },
		} :: { any }
	do
		table.insert(
			sheet,
			{
				x = 0,
				y = band[1],
				w = input.width,
				h = band[2],
				fill = Look.back,
				fade = 0.06,
				fades = band[3],
			} :: any
		)
	end

	-- Its name, the way to the next one, and to what isn't on it yet.
	local title = if def then def.name else gun.id
	local bx = x0 + math.min(math.ceil(Look.width(title, 40, scale)), area.w - s(500)) + s(24)
	Look.words(sheet, x0, s(NAME), bx - x0 - s(24), scale, title, { size = 40, bold = true })
	local free: { Gunsmith.Spot } = {}
	for _, spot in spots do
		if not spot.closed and spot.item == nil then
			table.insert(free, spot)
		end
	end
	if #free > 0 then
		Look.button(sheet, bx, s(NAME + 2), s(230), s(44), scale, {
			text = "Add a part",
			note = `{#free} free`,
			action = { name = "add", arg = nil },
			noteColour = if input.adding and place == nil then Look.ink else nil,
			main = input.adding and place == nil,
		})
		bx += s(242)
	end
	if input.guns > 1 then
		Look.button(sheet, bx, s(NAME + 2), s(210), s(44), scale, {
			text = "Next gun",
			note = `{input.index} of {input.guns}`,
			action = { name = "next", arg = nil },
		})
	end
	if side == 0 then
		Look.keys(sheet, area.x + area.w, s(NAME + 6), s(36), scale, {
			{ key = "Click", text = "Change a part" },
			{ key = "Drag", text = "Turn" },
			{ key = "Wheel", text = "Closer" },
		})
	end

	-- A point on every part, and on the free places when they are wanted.
	type Stand = { spot: Gunsmith.Spot, x: number, y: number, lit: boolean }
	local stands: { Stand } = {}
	for _, spot in spots do
		local lit = spot == chosen or is(spot, input.over)
		-- Without a magazine it's hardly a gun, so that place always shows.
		local bare = spot.slot.must or spot.slot.name == "magazine"
		if not spot.closed and (spot.item ~= nil or bare or input.adding or lit) then
			local x, y = project(input, camera, point(gun, spots, spot))
			table.insert(stands, { spot = spot, x = x, y = y, lit = lit })
		end
	end
	apart(stands, s(DOT + 8))
	for _, stand in stands do
		local spot, filled = stand.spot, stand.spot.item ~= nil
		local colour = if spot == chosen
			then Look.amber
			elseif spot.slot.must and not filled then Look.bad
			else Look.bone
		local dot = s(if stand.lit then DOT + 6 elseif filled and input.adding then DOT - 4 else DOT)
		table.insert(sheet, {
			x = stand.x - dot / 2,
			y = stand.y - dot / 2,
			w = dot,
			h = dot,
			fill = colour,
			-- The free ones are what it's about then.
			fade = if filled and input.adding and not stand.lit then 0.6 else 0,
			line = Look.back,
			round = dot / 2,
		})
		if not filled then
			-- Nothing on it yet: only a ring.
			local hole = dot - 2 * math.max(2, s(4))
			table.insert(sheet, {
				x = stand.x - hole / 2,
				y = stand.y - hole / 2,
				w = hole,
				h = hole,
				fill = Look.back,
				round = hole / 2,
			})
		end
		-- Bigger than it looks, so that it can be hit, but never over another one.
		local reach = s(DOT * 2.4)
		for _, other in stands do
			if other ~= stand then
				local far = math.max(math.abs(other.x - stand.x), math.abs(other.y - stand.y))
				reach = math.min(reach, math.max(far, 1))
			end
		end
		table.insert(sheet, {
			x = stand.x - reach / 2,
			y = stand.y - reach / 2,
			w = reach,
			h = reach,
			action = { name = "place", arg = { holder = spot.holder.uid, slot = spot.slot.name } },
		})
	end
	-- What the part under the mouse is, beside the gun: above it or below it.
	for _, stand in stands do
		local spot = stand.spot
		if is(spot, input.over) and (spot ~= chosen or side == 0) then
			local w, h = s(CARD), s(if spot.item then TALL else 40)
			local above = stand.y < area.y + area.h / 2
			local x = math.clamp(stand.x - w / 2, area.x, area.x + area.w - w)
			local y = if above
				then math.max(area.y - s(6), stand.y - s(70) - h)
				else math.min(area.y + area.h - h, stand.y + s(70))
			local from = stand.y + (if above then -1 else 1) * s(DOT / 2 + 3)
			line(sheet, stand.x, from, stand.x, if above then y + h else y, math.max(1, s(2)), Look.bone, 0.2)
			table.insert(
				sheet,
				{ x = x, y = y, w = w, h = h, fill = Look.back, fade = 0.06, line = Look.dim } :: any
			)
			Look.words(sheet, x + s(12), y + s(6), w - s(24), scale, name(spot.slot.name), {
				size = Look.small,
				colour = if spot.item then Look.dim else Look.text,
			})
			local item, part = spot.item, spot.part
			if item and part then
				local letters = Look.small
					* math.min(1, (w - s(24)) / Look.width(part.name, Look.small, scale))
				Look.words(
					sheet,
					x + s(12),
					y + s(30),
					w - s(24),
					scale,
					part.name,
					{ size = letters, bold = true }
				)
				table.insert(
					sheet,
					{ x = x, y = y + s(58), w = w, h = h - s(62), picture = item.id, pad = 0.06 } :: any
				)
			end
		end
	end

	-- At the foot: what the gun does, and what the part under the mouse would change.
	local fx, fy = x0, bottom - s(PANEL) + s(12)
	local fw, fh = area.w, s(PANEL - 12)
	local now = GunsmithLayout.stats(gun)
	local trial = if input.hover and place then with(gun, place, input.hover) else nil
	local after = if trial then GunsmithLayout.stats(trial) else nil
	local between = s(32)
	local column = math.floor((fw - between * (COLUMNS - 1)) / COLUMNS)
	local rows = math.ceil(#now / COLUMNS)
	local step = math.floor(fh / rows)
	for i, stat in now do
		local x = fx + (i - 1) // rows * (column + between)
		local sy = fy + (i - 1) % rows * step
		local new = if after then after[i] else nil
		local text, tone = stat.text, nil
		if new and new.text ~= stat.text then
			text = new.text
			tone = if (new.value - stat.value) * stat.good > 0 then Look.good else Look.bad
		end
		Look.meter(
			sheet,
			x,
			sy,
			column,
			scale,
			stat.label,
			text,
			stat.share,
			Look.bone,
			if new and new.share and tone then { share = new.share, colour = tone } else nil
		)
	end

	-- Over it what a quest wants of this kind of gun. A part under the mouse counts already.
	for _, order in input.orders or {} do
		local terms = Orders.terms(order.task, trial or gun)
		if terms[1] == nil or not terms[1].met then
			continue
		end
		local h = math.ceil(Look.small * scale * 1.2)
		local y = fy - s(16) - h
		local x = fx + math.ceil(Look.width(order.name, Look.small, scale)) + s(22)
		Look.words(sheet, fx, y, x - fx, scale, order.name, { size = Look.small, bold = true })
		for i = 2, #terms do
			local term = terms[i]
			local text = string.gsub(term.text, "^with ", "")
			local w = math.ceil(Look.width(text, Look.small, scale)) + s(8)
			local mark = s(10)
			local my = y + math.floor((h - mark) / 2)
			if term.met then
				table.insert(sheet, { x = x, y = my, w = mark, h = mark, fill = Look.good } :: any)
			else
				Sheet.box(sheet, x, my, mark, mark, Look.dim, 0)
			end
			Look.words(
				sheet,
				x + mark + s(8),
				y,
				w,
				scale,
				text,
				{ size = Look.small, colour = if term.met then Look.good else Look.text }
			)
			x += mark + s(8) + w + s(20)
		end
		break
	end

	-- Right: the parts for the chosen place.
	local open = (input.width + 1920 * scale) / 2 - RIGHT * scale
	local edge = math.floor(input.width - (input.width - open) * side)
	local rx = edge + s(GAP + 6)
	local rw = edge + s(RIGHT - Look.EDGE) - rx
	local listTop = s(NAME + 118)
	local listHeight = bottom - listTop
	local most = 0
	if chosen and place and side > 0 then
		table.insert(
			sheet,
			{ x = edge, y = 0, w = input.width - edge, h = input.height, fill = Look.back, cover = true } :: any
		)
		Sheet.box(sheet, edge, 0, 1, input.height, Look.line, 0.4)
		local fitted = if chosen.item then chosen.item.id else nil
		local choices: { Gunsmith.Choice } = {}
		local hidden = 0
		for _, choice in Gunsmith.choices(gun, place.holder, place.slot) do
			local on = choice.part.id == fitted
			if Items.get(choice.part.id) then
				if input.all or on or (input.owned[choice.part.id] or 0) > 0 then
					table.insert(choices, choice)
				else
					hidden += 1
				end
			end
		end
		local function rank(choice: Gunsmith.Choice): number
			local on = choice.part.id == fitted
			local have = (input.owned[choice.part.id] or 0) > 0
			return (if on then 0 else 4) + (if have then 0 else 2) + (if choice.problem then 1 else 0)
		end
		table.sort(choices, function(a, b)
			local ra, rb = rank(a), rank(b)
			if ra ~= rb then
				return ra < rb
			end
			local pa, pb = Numbers[a.part.id].price, Numbers[b.part.id].price
			return if pa ~= pb then pa < pb else a.part.id < b.part.id
		end)

		local gap = s(8)
		local w, h, strip = (rw - gap - s(14)) // 2, s(PART), s(STRIP)
		most = math.max(0, math.ceil(#choices / 2) * (h + gap) - gap - listHeight)
		local scroll = math.clamp(input.scroll, 0, most)
		for i, choice in choices do
			local x = rx + (i - 1) % 2 * (w + gap)
			local ty = listTop + (i - 1) // 2 * (h + gap) - scroll
			if ty + h > listTop and ty < listTop + listHeight then
				local part = choice.part
				local fits = part.id == fitted
				local have = input.owned[part.id] or 0
				local can = choice.problem == nil and (have > 0 or fits)
				local note = if fits
					then "On the gun"
					elseif have > 1 then `{have} in your stash`
					elseif have > 0 then "In your stash"
					else `{Sheet.number(Numbers[part.id].price)} Marks`
				local fade = if can then nil else 0.5
				Look.tile(sheet, x, ty, w, h - strip, scale, {
					picture = part.id,
					sort = "part",
					name = part.name,
					apart = true,
					fade = fade,
				})
				local lit = fits or input.hover == part.id
				table.insert(
					sheet,
					{
						x = x + 1,
						y = ty + h - strip,
						w = w - 1,
						h = strip,
						fill = if fits then Look.bone else Look.cell,
						line = Look.line,
					} :: any
				)
				local ink = if fits then Look.ink else nil
				local function word(text: string, at: number, bold: boolean, colour: Style.Colour)
					local letters = Look.small
						* math.min(1, (w - s(14)) / Look.width(text, Look.small, scale))
					Look.words(sheet, x + s(9), ty + h - strip + at, w - s(14), scale, text, {
						size = letters,
						bold = bold,
						colour = ink or colour,
					})
				end
				word(
					if choice.problem then why(choice) else effect(part),
					s(3),
					true,
					if choice.problem then Look.bad else Look.text
				)
				word(note, s(29), false, if have > 0 then Look.good else Look.dim)
				-- The whole of it can be clicked, and has an edge when the mouse is on it.
				table.insert(
					sheet,
					{
						x = x + 1,
						y = ty + 1,
						w = w - 1,
						h = h - 1,
						line = if lit then Look.bone else Look.line,
						action = (if fits then { name = "off" } else { name = "part", arg = part.id }) :: any,
					} :: any
				)
			end
		end
		-- Drawn after the tiles, so they scroll away under it.
		for _, cover in { { 0, listTop - s(8) }, { bottom, input.height - bottom } } do
			table.insert(
				sheet,
				{
					x = rx - 1,
					y = cover[1],
					w = input.width - rx + 1,
					h = cover[2],
					fill = Look.back,
					cover = true,
				} :: any
			)
		end
		Look.scroll(sheet, rx + rw - s(6), listTop, listHeight, scale, most + listHeight, scroll)
		Look.heading(
			sheet,
			rx,
			s(NAME + 6),
			rw,
			scale,
			name(place.slot),
			if chosen.part then chosen.part.name else "Empty"
		)
		local offW = if chosen.item then s(130) else 0
		Page.tabs(sheet, rx, s(NAME + 48), rw - offW, scale, {
			{ text = "In stash", action = { name = "all", arg = false } },
			{ text = "All that fit", action = { name = "all", arg = true } },
		}, if input.all then 2 else 1)
		if chosen.item then
			Look.button(
				sheet,
				rx + rw - offW + s(8),
				s(NAME + 48),
				offW - s(8),
				math.floor(54 * scale),
				scale,
				{
					text = "Take off",
					middle = true,
					action = { name = "off", arg = nil },
				}
			)
		end
		if #choices == 0 then
			local text = if hidden > 0
				then `{hidden} parts fit, but none is in your stash`
				else "Nothing fits here yet"
			Look.words(sheet, rx, listTop, rw, scale, text, { colour = Look.dim })
		end
	elseif side > 0 then
		-- The places with nothing on them, those you have something for first.
		table.insert(
			sheet,
			{ x = edge, y = 0, w = input.width - edge, h = input.height, fill = Look.back, cover = true } :: any
		)
		Sheet.box(sheet, edge, 0, 1, input.height, Look.line, 0.4)
		Look.heading(sheet, rx, s(NAME + 6), rw, scale, "Add a part", `{#free} free places`)
		local fits = input.fits or {}
		type Row = { spot: Gunsmith.Spot, have: number }
		local rows: { Row } = {}
		for _, spot in free do
			table.insert(rows, { spot = spot, have = (fits[spot.path] or 0) :: number } :: Row)
		end
		table.sort(rows, function(a: Row, b: Row): boolean
			local ma, mb = a.spot.slot.must == true, b.spot.slot.must == true
			if ma ~= mb then
				return ma
			elseif a.have ~= b.have then
				return a.have > b.have
			end
			return name(a.spot.slot.name) < name(b.spot.slot.name)
		end)
		local from = s(NAME + 62)
		local each = math.min(s(ROW), (bottom - from) // math.max(1, #rows))
		for i, row in rows do
			local spot = row.spot
			Look.button(sheet, rx, from + (i - 1) * each, rw, each - s(6), scale, {
				text = name(spot.slot.name),
				note = if row.have > 0
					then `{row.have} in your stash`
					elseif spot.slot.must then "Needed to fire"
					else "",
				noteColour = if row.have > 0 then Look.good elseif spot.slot.must then Look.bad else nil,
				quiet = row.have == 0 and not spot.slot.must,
				action = { name = "place", arg = { holder = spot.holder.uid, slot = spot.slot.name } },
			})
		end
	end

	-- Both strips lie over the list.
	Page.finish(sheet, input.width, input.height, {
		page = "guns",
		title = "Gunsmith",
		marks = input.money,
		notes = input.notes,
	})
	if warning then
		Look.words(sheet, (input.width - s(760)) // 2, s(15), s(760), scale, warning, {
			align = "middle",
			bold = true,
			colour = Look.bad,
		})
	end

	return { sheet = sheet, camera = camera, field = FIELD, most = most }
end

return GunsmithLayout
