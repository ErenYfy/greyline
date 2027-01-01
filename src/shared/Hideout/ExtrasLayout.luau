--!strict
-- The panels of the stations that do something of their own: gym, runner,
-- hatch, trophy wall, gun wall and gear stands. The rules are in Extras.
local Deals = require("../Traders/Deals")
local Extras = require("./Extras")
local Hideout = require("../Hideout")
local Items = require("../Items")
local Look = require("../Menu/Look")
local Page = require("../Menu/Page")
local Rows = require("./Rows")
local Sheet = require("../Menu/Sheet")
local Shown = require("../Inventory/Shown")
local Skills = require("../Progress/Skills")

type Item = Items.Item

export type State = {
	now: number,
	state: Hideout.State,
	stash: Item,
	person: Item?,
	skills: Skills.Saved?,
	pause: number?, -- how soon the runner is back, see Extras.away
	picked: { string }, -- for the hatch: uids
	page: number, -- of the tiles from the stash
}

type Spot = { x: number, y: number, w: number }

local ExtrasLayout = {}

-- What lies loose in the stash and passes the test.
local function loose(stash: Item, test: (item: Item) -> boolean): { Item }
	local found: { Item } = {}
	for _, grid in stash.grids or {} do
		for _, placed in grid do
			if test(placed.item) then
				table.insert(found, placed.item)
			end
		end
	end
	return found
end

-- The job that is going on, with a button for when it is over.
local function job(
	sheet: Sheet.Sheet,
	area: Page.Area,
	look: State,
	id: string,
	at: Spot,
	words: (left: string?) -> string,
	button: string
): number
	local going = look.state.jobs[id]
	if going == nil then
		return at.y
	end
	local left = going.ready - look.now
	return Rows.line(sheet, area, at.x, at.y, at.w, {
		text = words(if left > 0 then Page.time(left) else nil),
		button = button,
		action = if left <= 0 then { name = "collect", arg = id } else nil,
		share = 1 - left / math.max(1, going.took or 1),
	})
end

local function quiet(sheet: Sheet.Sheet, area: Page.Area, at: Spot, y: number, text: string)
	Look.words(sheet, at.x, y, at.w, area.s, text, { size = Look.small, colour = Look.dim })
end

-- How many rows of tiles fit until here.
local function rows(area: Page.Area, at: Spot, y: number, bottom: number): number
	return math.max(1, (bottom - y) // ((at.w - area.px(8) * 8) // 9 + area.px(8)))
end

type Draw = (sheet: Sheet.Sheet, area: Page.Area, look: State, at: Spot) -> ()

local function gym(sheet: Sheet.Sheet, area: Page.Area, look: State, at: Spot)
	local left = Extras.workouts(look.state, look.now)
	local y = Look.heading(sheet, at.x, at.y, at.w, area.s, "Work out", `{left} left today`)
	at.y = y
	y = job(sheet, area, look, "gym", at, function(time)
		return if time then `Working out, {time} left` else "Done. You feel it already"
	end, "Finish")
	for _, id in Extras.trains do
		for _, def in Skills.list do
			if def.id == id then
				local level = if look.skills then Skills.level(look.skills, id) else 0
				y = Rows.line(sheet, area, at.x, y, at.w, {
					text = `{def.name}, level {level}`,
					button = "Train",
					action = if left > 0 and look.state.jobs.gym == nil
						then { name = "workout", arg = id }
						else nil,
				})
			end
		end
	end
	quiet(sheet, area, at, y, "A workout takes 20 minutes. You can go into a raid meanwhile.")
end

local function runner(sheet: Sheet.Sheet, area: Page.Area, look: State, at: Spot)
	local y = Look.heading(sheet, at.x, at.y, at.w, area.s, "Send him out")
	at.y = y
	y = job(sheet, area, look, "runner", at, function(time)
		return if time then `Out there, back in {time}` else "He is back and he has something"
	end, "Take it")
	for _, errand in Extras.errands do
		local needs = errand.needs
		local has = Deals.has(look.stash, needs.id) >= needs.count
		y = Rows.line(sheet, area, at.x, y, at.w, {
			picture = needs.id,
			text = `{errand.name}: {Rows.many(needs.count, needs.id)}, {Page.time(
				Extras.away(errand, look.pause)
			)}`,
			button = "Send",
			action = if has and look.state.jobs.runner == nil
				then { name = "send", arg = errand.id }
				else nil,
		})
	end
	quiet(sheet, area, at, y, "The more the drifters like you, the sooner he is back.")
end

local function hatch(sheet: Sheet.Sheet, area: Page.Area, look: State, at: Spot)
	if look.state.jobs.hatch then
		at.y = Look.heading(sheet, at.x, at.y, at.w, area.s, "On the hatch")
		job(sheet, area, look, "hatch", at, function(time)
			return if time
				then `Something scrapes down there. {time} left`
				else "Something else lies there now"
		end, "Take it")
		return
	end
	local total = 0
	local things = loose(look.stash, function(item)
		return Extras.worth(item) ~= nil
	end)
	local tiles: { Rows.Tile } = {}
	table.sort(things, function(a: Item, b: Item)
		return (Extras.worth(a) :: number) > (Extras.worth(b) :: number)
	end)
	for _, item in things do
		local chosen = table.find(look.picked, item.uid) ~= nil
		total += if chosen then Extras.worth(item) :: number else 0
		table.insert(tiles, {
			picture = item.id,
			gun = Shown.of(item),
			note = if item.count then Sheet.number(item.count) else nil,
			chosen = chosen,
			action = { name = "pick", arg = item.uid },
		})
	end
	local y = Look.heading(
		sheet,
		at.x,
		at.y,
		at.w,
		area.s,
		"Leave something there",
		`{#look.picked} of {Extras.MOST_LEFT}`
	)
	local foot = area.bottom - area.px(44)
	Rows.tiles(sheet, area, at.x, y, at.w, rows(area, at, y, foot - area.px(8)), 1, tiles, 0, look.page)
	quiet(
		sheet,
		area,
		at,
		foot + area.px(12),
		if total > 0
			then `Worth {Sheet.number(math.floor(total))} Marks. The more, the better what comes back.`
			else "Pick things from your stash. You don't get them back."
	)
	Look.button(sheet, at.x + at.w - area.px(190), foot, area.px(190), area.px(44), area.s, {
		text = "Leave them",
		middle = true,
		main = true,
		action = if total > 0 then { name = "leave", arg = table.concat(look.picked, " ") } else nil,
	})
end

-- Two shelves of tiles: what hangs here and what could.
local function wall(
	sheet: Sheet.Sheet,
	area: Page.Area,
	look: State,
	at: Spot,
	wide: number,
	title: string,
	here: { Rows.Tile },
	places: number,
	there: { Rows.Tile },
	none: string
)
	local y = Look.heading(sheet, at.x, at.y, at.w, area.s, title, `{#here} of {places}`)
	y = Rows.tiles(sheet, area, at.x, y, at.w, 3, wide, here, places - #here, 0)
	y = Look.heading(sheet, at.x, y + area.px(8), at.w, area.s, "In your stash")
	if #there == 0 then
		quiet(sheet, area, at, y, none)
		return
	end
	Rows.tiles(sheet, area, at.x, y, at.w, rows(area, at, y, area.bottom), wide, there, 0, look.page)
end

local function trophies(sheet: Sheet.Sheet, area: Page.Area, look: State, at: Spot)
	local here: { Rows.Tile }, there: { Rows.Tile } = {}, {}
	for _, id in look.state.shown do
		table.insert(here, { picture = id, action = { name = "unhang", arg = id } })
	end
	for _, id in Extras.trophies do
		if table.find(look.state.shown, id) == nil and Deals.has(look.stash, id) > 0 then
			table.insert(there, { picture = id, action = { name = "hang", arg = id } })
		end
	end
	local none = "Watches, medals, lighters, coins, or what a boss carried."
	wall(sheet, area, look, at, 1, "On the wall", here, Extras.hangs(look.state), there, none)
end

local function guns(sheet: Sheet.Sheet, area: Page.Area, look: State, at: Spot)
	local here: { Rows.Tile }, there: { Rows.Tile } = {}, {}
	for _, gun in look.state.guns do
		table.insert(
			here,
			{ picture = gun.id, gun = Shown.of(gun), action = { name = "unrack", arg = gun.uid } }
		)
	end
	for _, gun in loose(look.stash, Extras.isGun) do
		table.insert(
			there,
			{ picture = gun.id, gun = Shown.of(gun), action = { name = "rack", arg = gun.uid } }
		)
	end
	wall(sheet, area, look, at, 2, "On the wall", here, Extras.pegs(look.state), there, "No guns there.")
end

-- In this order on a stand; the rest after them.
local WORN = { "helmet", "headset", "armor", "rig", "backpack", "primary", "secondary", "holster", "melee" }

local function tilesOf(set: { [string]: Item }): { Rows.Tile }
	local tiles: { Rows.Tile } = {}
	for _, slot in WORN do
		if set[slot] then
			table.insert(tiles, { picture = set[slot].id, gun = Shown.of(set[slot]) })
		end
	end
	return tiles
end

local function gear(sheet: Sheet.Sheet, area: Page.Area, look: State, at: Spot)
	local worn: { [string]: Item } = if look.person then look.person.parts or {} else {}
	local y = Look.heading(sheet, at.x, at.y, at.w, area.s, "What you wear")
	y = Rows.tiles(sheet, area, at.x, y, at.w, 1, 1, tilesOf(worn), 0, 0)
	for i = 1, Extras.stands(look.state) do
		local set = look.state.stands[i] or {}
		local empty = next(set) == nil
		y = Look.heading(sheet, at.x, y + area.px(6), at.w, area.s, `Stand {i}`)
		Look.button(sheet, at.x + at.w - area.px(210), y - area.px(40), area.px(210), area.px(36), area.s, {
			text = if empty then "Hang yours here" else "Change into it",
			middle = true,
			size = Look.small,
			action = { name = "swap", arg = tostring(i) },
		})
		y = Rows.tiles(sheet, area, at.x, y, at.w, 1, 1, tilesOf(set), if empty then 9 else 0, 0)
	end
end

local draws: { [string]: Draw } = {
	gym = gym,
	runner = runner,
	hatch = hatch,
	trophies = trophies,
	guns = guns,
	gear = gear,
}

-- False when this station has nothing of its own.
function ExtrasLayout.draw(sheet: Sheet.Sheet, area: Page.Area, look: State, id: string, at: Spot): boolean
	local draw = draws[id]
	if draw and Hideout.level(look.state, id) > 0 then
		draw(sheet, area, look, at)
	end
	return draw ~= nil
end

return ExtrasLayout
