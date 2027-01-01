--!strict
-- The inventory screen. Shared/Menu/InventoryLayout decides where everything
-- goes and InventoryMoves what an action means; this file only draws boxes and
-- listens to the mouse, a finger or a controller (Pointer).
--
-- Drag to move · R turns · Shift-drag asks how many · Ctrl-click moves quickly,
-- also everything the mouse is pulled over · Alt-click puts it on · twice, or the wheel, for a closer look · Del drops it ·
-- right click for more · 4 to 9 put what is under the mouse on that key ·
-- a click on pockets, a rig or a bag nobody went through yet searches them first.
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Body = require(ReplicatedStorage.Shared.Health.Body)
local ChoiceLayout = require(ReplicatedStorage.Shared.Menu.ChoiceLayout)
local Collection = require(ReplicatedStorage.Shared.Progress.Collection)
local Compare = require(ReplicatedStorage.Shared.Menu.Compare)
local Containers = require("./Containers")
local Dusk = require("./Dusk")
local Foresee = require(ReplicatedStorage.Shared.Inventory.Foresee)
local Furniture = require(ReplicatedStorage.Shared.Map.Containers)
local Habits = require("./Habits")
local Health = require("./Health")
local HealthSheet = require(ReplicatedStorage.Shared.Menu.HealthSheet)
local Injuries = require(ReplicatedStorage.Shared.Health.Injuries)
local Input = require("./Input")
local InspectLayout = require(ReplicatedStorage.Shared.Menu.InspectLayout)
local Interact = require("./Interact")
local Inventory = require(ReplicatedStorage.Shared.Inventory)
local InventoryClient = require("./InventoryClient")
local InventoryLayout = require(ReplicatedStorage.Shared.Menu.InventoryLayout)
local InventoryMoves = require(ReplicatedStorage.Shared.Menu.InventoryMoves)
local InventorySheet = require(ReplicatedStorage.Shared.Menu.InventorySheet)
local Items = require(ReplicatedStorage.Shared.Items)
local MapPage = require("./MapPage")
local Look = require(ReplicatedStorage.Shared.Menu.Look)
local MenuSounds = require("./MenuSounds")
local Mirror = require("./Mirror")
local Needs = require(ReplicatedStorage.Shared.Progress.Needs)
local Night = require(ReplicatedStorage.Shared.Raid.Night)
local Net = require(ReplicatedStorage.Shared.Net)
local Own = require("./Own")
local Uses = require(ReplicatedStorage.Shared.Items.Uses)
local Pointer = require("./Pointer")
local ProgressClient = require("./ProgressClient")
local Quick = require(ReplicatedStorage.Shared.Inventory.Quick)
local Reasons = require(ReplicatedStorage.Shared.Menu.Reasons)
local Care = require(ReplicatedStorage.Shared.Health.Care)
local Said = require("./Said")
local Search = require(ReplicatedStorage.Shared.Inventory.Search)
local Set = require(ReplicatedStorage.Shared.Menu.Set)
local Sheet = require(ReplicatedStorage.Shared.Menu.Sheet)
local SheetView = require("./SheetView")
local Shown = require(ReplicatedStorage.Shared.Inventory.Shown)
local SplitLayout = require(ReplicatedStorage.Shared.Menu.SplitLayout)
local Stamina = require(ReplicatedStorage.Shared.Stamina)
local Style = require(ReplicatedStorage.Shared.Menu.Style)
local TipLayout = require(ReplicatedStorage.Shared.Menu.TipLayout)
local Tripwires = require("./Tripwires")
local Turntable = require("./Turntable")
local Zones = require(ReplicatedStorage.Shared.Health.Zones)
local Zoom = require(ReplicatedStorage.Shared.Menu.Zoom)

type Drag = {
	root: string,
	item: Items.Item,
	turned: boolean,
	some: boolean, -- asks how many of them
	startX: number,
	startY: number,
	moving: boolean,
	by: Pointer.Kind,
}

-- What moves where something is just being found.
type Seeker = { frame: Frame, glass: Frame, dark: Frame, glint: Frame }

local InventoryScreen = {}

local FONT = Font.new(Look.font, Enum.FontWeight.Regular)
local START_DRAG = 5 -- pixels before a press becomes a drag
local TWICE = 0.6 -- seconds between two presses that count as one
local GLINT = 0.55 -- seconds a thing just found stays lit
local LOOK_AGAIN = 0.4 -- seconds between checks for things nearby
local ROLLS = 0.35 -- seconds something is held at the end of a column until it scrolls
local PULL = 700 -- pixels per second a page moves with something carried to its edge
local DOUBLE = 0.32 -- seconds between two clicks that count as one
local REST = 0.4 -- seconds the mouse stays on something before its name shows
local BUSY = 1.2 -- seconds after the last round that a magazine still counts as being filled

local QUICK: { [EnumItem]: string } = {
	[Enum.KeyCode.Four] = "4",
	[Enum.KeyCode.Five] = "5",
	[Enum.KeyCode.Six] = "6",
	[Enum.KeyCode.Seven] = "7",
	[Enum.KeyCode.Eight] = "8",
	[Enum.KeyCode.Nine] = "9",
}

local gui: ScreenGui
local page: Frame -- everything on the screen; on a phone it is wider than that
local pan = 0 -- how far the page is moved to the left
local backView: SheetView.SheetView
local below: { ScreenGui } = {} -- under it: the ground, then the soldier, who is drawn all the time
local layers: { Frame } = {} -- moved like the page
local fixedView: SheetView.SheetView
local fixed: Sheet.Sheet = {}
local over: number? = nil -- what the mouse is on, of the fixed things
local parts: { [InventoryLayout.Column]: { frame: Frame, view: SheetView.SheetView } } = {} :: any
local mirror: Mirror.Mirror
local goTo: ((page: string, uid: string?) -> ())? = nil
local waiting: (() -> { [string]: string })? = nil -- where something waits in the lobby
local hover: Frame
local seeker: Seeker
local ghost: Frame
local ghostView: SheetView.SheetView
local notice: TextLabel
local layout: InventoryLayout.Layout? = nil
local scroll: { [InventoryLayout.Column]: number } = { worn = 0, carried = 0, other = 0 }
local drag: Drag? = nil
local known: { [string]: Items.Item } = {} -- what was searched, as it was before
local found: { uid: string, at: number }? = nil -- the last thing that turned up
local aimed: Zones.Zone? = nil -- medicine is held over it
local looking: { string } = {}
local wanted: string? = nil -- what they went to search; it stands above what else is near
local opened: { { root: string, bag: string } } = {} -- bags and cases that are looked into

-- The menu of one item, where it was asked for.
type Menu = {
	name: string,
	choices: { InventoryMoves.Choice },
	why: { string? },
	x: number,
	y: number,
	item: ChoiceLayout.Box?,
}
local menu: Menu? = nil
local menuAt: ChoiceLayout.Box? = nil -- the thing the last one was about
local menuSheet: Sheet.Sheet = {}
local menuBox: ChoiceLayout.Box? = nil
local menuView: SheetView.SheetView

-- The closer look at one item: a window that can be moved, with the item to turn.
type Closer = { root: string, uid: string, x: number?, y: number? }
local closer: Closer? = nil
local closerOut: InspectLayout.Out? = nil
local closerView: SheetView.SheetView
local table3d: Turntable.Turntable
local held: { what: "window" | "item" | "slider", at: Vector2 }? = nil -- what the mouse holds on to

-- How many of a stack.
type Splitter = {
	title: string,
	item: Items.Item,
	count: number,
	most: number,
	act: (count: number) -> InventoryMoves.Ask?,
}
local splitter: Splitter? = nil
local splitSheet: Sheet.Sheet = {}
local track: SplitLayout.Box? = nil
local splitView: SheetView.SheetView

type Words = TipLayout.Line
local tipView: SheetView.SheetView
local rested: { uid: string, since: number }? = nil -- what the mouse is on, and since when
local waits = 0 -- how long something has been held at the end of a column
local clicked: { uid: string, at: number }? = nil
-- Ctrl and the button held down: everything the mouse goes over moves quickly.
local gliding: { root: string, done: { [string]: boolean } }? = nil

local rounds: { [string]: { count: number, at: number } } = {} -- magazines, and when that changed
local lookedAt = 0
local noticeUntil = 0
local open = false
local TABS: { "Gear" | "Health" | "Map" } = { "Gear", "Health", "Map" }
local tab: "Gear" | "Health" | "Map" = "Gear"
local injuries: { state: Injuries.State, speed: number }? = nil -- in the lobby
local ill: { input: HealthSheet.Input, sheets: { [InventoryLayout.Column]: Sheet.Sheet } }? = nil -- what is drawn of it
local pointed: { [InventoryLayout.Column]: number? } = {} -- and what the mouse is on there

local function colour(c: Style.Colour): Color3
	return Color3.fromRGB(c[1], c[2], c[3])
end

local function box(parent: Instance, x: number, y: number, w: number, h: number, fill: Style.Colour): Frame
	local frame = Instance.new("Frame")
	frame.Position = UDim2.fromOffset(x, y)
	frame.Size = UDim2.fromOffset(w, h)
	frame.BackgroundColor3 = colour(fill)
	frame.BorderSizePixel = 0
	frame.Parent = parent
	return frame
end

-- What the third column shows.
local function others(): { Items.Item }
	local list = {}
	-- In the lobby the stash is always there.
	for _, root in InventoryClient.roots() do
		if Inventory.home(root) then
			table.insert(list, root)
		end
	end
	for _, uid in looking do
		local root = InventoryClient.roots()[uid]
		if root then
			table.insert(list, root)
		end
	end
	return list
end

-- Marks in the stash, for the bar at the top. Only the lobby shows a stash.
local function money(): number?
	local total: number? = nil
	for _, root in others() do
		if Inventory.home(root) then
			total = total or 0
			Inventory.walk(root, function(item)
				if item.id == "marks" then
					total = (total :: number) + Inventory.count(item)
				end
				return false
			end)
		end
	end
	return total
end

-- How you are. At home there is no hunger, and your health is what the last raid left.
local function meters(person: Items.Item, home: boolean): { InventorySheet.Meter }
	local list: { InventorySheet.Meter } = {}
	local now = if injuries then workspace:GetServerTimeNow() else 0
	local body = if home then HealthSheet.home(injuries, now) else Health.body()
	if body then
		local hp, most = Body.total(body)
		local function add(name: string, value: number, of: number, c: Style.Colour)
			table.insert(
				list,
				{ name = name, value = tostring(math.ceil(value)), share = value / of, colour = c }
			)
		end
		add("Health", hp, most, Look.health)
		if not home and Body.bleeding(body) then
			list[1].alarm = "Bleeding"
		end
		if not home then
			add("Water", body.water, 100, Look.water)
			add("Energy", body.energy, 100, Look.energy)
		end
	end
	table.insert(list, InventorySheet.armor(person))
	local weight = Inventory.weight(person)
	table.insert(list, {
		name = "Weight",
		value = string.format("%.1f kg", weight),
		share = weight / Stamina.FULL,
		colour = if weight > Stamina.LIGHT then Look.amber else Look.weight,
	})
	return list
end

-- Those that are still there.
local function openedNow(): { { root: Items.Item, bag: Items.Item } }
	local list = {}
	for i = #opened, 1, -1 do
		local root = InventoryClient.roots()[opened[i].root]
		local place = root and Inventory.find(root, opened[i].bag)
		if root and place and place.grid then
			table.insert(list, { root = root, bag = place.item })
		else
			table.remove(opened, i)
		end
	end
	return list
end

local function shut(bag: string)
	for i = #opened, 1, -1 do
		if opened[i].bag == bag then
			table.remove(opened, i)
		end
	end
end

local function drawTip(lines: { Words })
	local size, at = gui.AbsoluteSize, Pointer.at()
	tipView:draw(Dusk.dim(TipLayout(size.X, size.Y, Zoom.scale(size.X, size.Y), at.X, at.Y, lines)))
end

local function drawMenu()
	local size, now = gui.AbsoluteSize, menu
	if now == nil then
		menuSheet, menuBox = {}, nil
	else
		menuSheet, menuBox = ChoiceLayout.solve({
			width = size.X,
			height = size.Y,
			scale = Zoom.scale(size.X, size.Y),
			x = now.x,
			y = now.y,
			item = now.item,
			name = now.name,
			choices = now.choices,
			why = now.why,
			keys = Pointer.kind() == "mouse",
		})
		Dusk.dim(menuSheet)
	end
	local at = Pointer.at()
	local _, on = Sheet.at(menuSheet, at.X, at.Y)
	menuView:draw(menuSheet, on)
end

local function drawSplitter()
	local size, now = gui.AbsoluteSize, splitter
	if now == nil then
		splitSheet, track = {}, nil
	else
		splitSheet, track = SplitLayout.solve({
			width = size.X,
			height = size.Y,
			scale = Zoom.scale(size.X, size.Y),
			id = now.item.id,
			title = now.title,
			count = now.count,
			most = now.most,
			all = Inventory.count(now.item),
			keys = Pointer.kind() == "mouse",
		})
		Dusk.dim(splitSheet)
	end
	local at = Pointer.at()
	local _, on = Sheet.at(splitSheet, at.X, at.Y)
	splitView:draw(splitSheet, on)
end

-- The closer look at one item, over everything else.
-- In a raid: that they never brought one of these out.
local function newKind(id: string): string?
	local brought = Habits.brought()
	return if brought and InventoryClient.stash() == nil then Collection.line(brought, id) else nil
end

local function drawCloser()
	local size, now = gui.AbsoluteSize, closer
	local root = now and InventoryClient.roots()[now.root]
	local place = now and root and Inventory.find(root, now.uid)
	if now == nil or place == nil then
		closer, closerOut = nil, nil
		closerView:draw({})
		table3d:show(nil)
		return
	end
	local item = place.item
	local progress, person = ProgressClient.get(), InventoryClient.person()
	local needs = if progress then Needs.lines(progress, item) else {}
	for _, line in Habits.wantedLines(item.id) do
		table.insert(needs, line)
	end
	local new = newKind(item.id)
	if new then
		table.insert(needs, new)
	end
	table3d:show(item)
	local out = InspectLayout.solve({
		width = size.X,
		height = size.Y,
		scale = Zoom.scale(size.X, size.Y),
		item = item,
		other = Compare(person, item),
		needs = needs,
		uses = Uses.lines(item.id),
		x = now.x,
		y = now.y,
		solid = table3d:ready(),
		device = Pointer.kind(),
	})
	Dusk.dim(out.sheet)
	closerOut = out
	local at = Pointer.at()
	local _, on = Sheet.at(out.sheet, at.X, at.Y)
	closerView:draw(out.sheet, on)
	table3d:place(out.stage.x, out.stage.y, out.stage.w, out.stage.h)
end

-- How full a magazine is while rounds go into it or out of it.
local function filling(uid: string): number?
	local seen = rounds[uid]
	if seen == nil or os.clock() - seen.at > BUSY then
		return nil
	end
	local person = InventoryClient.person()
	for _, root in { person, InventoryClient.stash() } :: { Items.Item } do
		local place = Inventory.find(root, uid)
		local def = place and Items.get(place.item.id)
		local takes: { caliber: string, size: number }? = def and (def.magazine or def.holds)
		if takes then
			return seen.count / takes.size
		end
	end
	return nil
end

-- Notes which magazines have more or fewer rounds than before.
local function countRounds()
	local now, was = {}, rounds
	for _, root in InventoryClient.roots() do
		Inventory.walk(root, function(item)
			local inside = item.rounds
			if inside then
				local before = was[item.uid]
				now[item.uid] = if before and before.count == #inside
					then before
					else { count = #inside, at = if before then os.clock() else -math.huge }
			end
			return false
		end)
	end
	rounds = now
end

-- Puts a box over a place in a column. False when that is scrolled away.
local function lay(frame: Frame, column: InventoryLayout.Box, at: InventoryLayout.Box): boolean
	local top, bottom = math.max(at.y, column.y), math.min(at.y + at.h, column.y + column.h)
	frame.Position = UDim2.fromOffset(at.x, top)
	frame.Size = UDim2.fromOffset(at.w, math.max(0, bottom - top))
	return bottom > top
end

-- The glass that wanders over the next thing, and the light on the last one.
local function seek()
	local made = layout
	if made == nil then
		return
	end
	local finding, last = made.finding, found
	seeker.frame.Visible = finding ~= nil and lay(seeker.frame, made.columns[finding.column], finding)
	if finding then
		-- The dark goes from it bit by bit.
		local left = math.clamp((finding.till - workspace:GetServerTimeNow()) / finding.time, 0, 1)
		seeker.dark.Size = UDim2.fromScale(1, left)
		local size, t = math.floor(made.cell * 0.32), os.clock() * 4.2
		seeker.glass.Size = UDim2.fromOffset(size, size)
		seeker.glass.Position = UDim2.new(
			0.5,
			math.cos(t) * made.cell * 0.11 - size * 0.12,
			0.5,
			math.sin(t) * made.cell * 0.11 - size * 0.12
		)
	end
	local lit = false
	if last then
		local left = 1 - (os.clock() - last.at) / GLINT
		if left <= 0 then
			found = nil
		end
		for _, tile in made.tiles do
			if left > 0 and tile.item.uid == last.uid then
				lit = lay(seeker.glint, made.columns[tile.column], tile)
				seeker.glint.BackgroundTransparency = 1 - 0.5 * left * left
			end
		end
	end
	seeker.glint.Visible = lit
end

-- Shown for the very first time it has no size yet: the page was laid out for nothing
-- and the camera got lost.
local function extent(): Vector2
	local size = gui.AbsoluteSize
	return if size.X < 1 or size.Y < 1 then workspace.CurrentCamera.ViewportSize else size
end

local function draw()
	local person = InventoryClient.person()
	if not open then
		return
	end
	if person == nil then
		InventoryScreen.close()
		return
	end
	local size = extent()
	local scale = Zoom.scale(size.X, size.Y)
	local least = if tab == "Health" then HealthSheet.LEAST else 1920
	local wide = math.max(size.X, math.floor(least * scale + 0.5))
	pan = Zoom.keep(pan, wide, size.X)
	page.Size = UDim2.fromOffset(wide, size.Y)
	page.Position = UDim2.fromOffset(-math.floor(pan), 0)
	for _, layer in layers do
		layer.Position = page.Position
	end
	local around, cash = others(), money()
	local chart = MapPage.chart()
	if tab == "Map" and chart == nil then
		tab = "Gear"
	end
	local wounds = tab == "Health"
	local inside = false
	for _, root in around do
		inside = inside or Furniture.holds(root.id) or (root.id == "@person" and root.uid == wanted)
	end
	local made = InventoryLayout.solve({
		map = tab == "Map",
		width = wide,
		height = size.Y,
		scale = scale,
		lobby = cash ~= nil,
		health = wounds,
		person = person,
		others = around,
		opened = openedNow(),
		scroll = scroll,
		hidden = Habits.hidden,
		keyOf = Habits.keyOf,
		needed = Needs.marker(ProgressClient.get()),
		wanted = Habits.marker(),
	})
	layout = made
	for _, root in { person, table.unpack(around) } do
		local last = known[root.uid]
		local new = last and Search.found(last, root)
		if new then
			found = { uid = new.uid, at = os.clock() }
		end
		local next, before = root.finding, last and last.finding
		if next and root.uid == wanted and (before == nil or before.till ~= next.till) then
			Interact.rummage(root.uid)
		end
		known[root.uid] = root
	end
	local health: HealthSheet.Input? = nil
	if wounds then
		local best = if cash then nil else Health.remedy()
		local def = best and Items.get(best.id)
		local goes = best and HealthSheet.goes(Health.body(), best)
		health = {
			w = made.columns.worn.w,
			h = made.columns.worn.h,
			s = scale,
			body = if cash then nil else Health.body(),
			best = if def then def.short .. (if goes then `, {string.lower(goes)}` else "") else nil,
			injuries = injuries,
			now = workspace:GetServerTimeNow(),
			money = cash,
			over = if drag and drag.moving then aimed else nil,
		}
	end
	local sheets = InventorySheet.build(made, {
		inside = inside,
		health = health,
		map = if chart and tab == "Map" then MapPage.input(chart, wide, size.Y, scale) else nil,
		chart = chart ~= nil,
		night = if cash then 0 else Night.depth(Lighting.ClockTime),
		width = wide,
		height = size.Y,
		money = cash,
		notes = if waiting then waiting() else nil,
		meters = meters(person, cash ~= nil),
		busy = filling,
		dragging = if drag and drag.moving then drag.item.uid else nil,
		scroll = scroll,
		device = Pointer.kind(),
	})
	ill = if health then { input = health, sheets = sheets.columns } else nil
	fixed = sheets.fixed
	backView:draw(sheets.back)
	fixedView:draw(fixed, over)
	for name, column in made.columns do
		local part = parts[name]
		part.frame.Position = UDim2.fromOffset(column.x, column.y)
		part.frame.Size = UDim2.fromOffset(column.w, column.h)
		part.view:draw(sheets.columns[name], if ill then pointed[name] else nil)
	end
	mirror.frame.Position = UDim2.fromOffset(made.soldier.x, made.soldier.y)
	mirror.frame.Size = UDim2.fromOffset(made.soldier.w, made.soldier.h)
	mirror.frame.Visible = cash == nil and tab ~= "Map" -- in the lobby they stand behind the screen
	drawCloser()
end

function InventoryScreen.why(why: string): string
	return Reasons(why)
end

local function tell(words: string)
	notice.Text = words
	noticeUntil = os.clock() + 2.5
end

local function say(why: string)
	tell(Reasons(why))
end

local function reason(ask: InventoryMoves.Ask): string
	return Reasons(ask.problem or "", ask.item, ask.onto, InventoryClient.person())
end

local function inspect(root: string, uid: string)
	local before = closer
	-- The next one opens where the window was put.
	closer = { root = root, uid = uid, x = before and before.x, y = before and before.y }
	table3d:face()
	drawCloser()
end

-- Asks how many, from half of them on.
local function askHow(
	title: string,
	item: Items.Item,
	most: number,
	act: (count: number) -> InventoryMoves.Ask?
)
	splitter = { title = title, item = item, most = most, count = math.max(1, most // 2), act = act }
	drawSplitter()
end

-- The words for a case, where the menu was that asked for them.
local function pickLabel(ask: InventoryMoves.Ask)
	local item, at = ask.item, Pointer.at()
	if item == nil then
		return
	end
	local list = InventoryMoves.labels(ask.args[1], item)
	menu = {
		name = "What is in it",
		choices = list,
		why = {},
		x = at.X,
		y = at.Y,
		item = menuAt,
	}
	drawMenu()
end

local function send(ask: InventoryMoves.Ask?)
	if ask == nil then
		return
	elseif ask.problem then
		tell(reason(ask))
	elseif ask.name == "open" then
		-- The newest stands on top.
		shut(ask.args[2])
		table.insert(opened, { root = ask.args[1], bag = ask.args[2] })
		local root = InventoryClient.roots()[ask.args[1]]
		local place = root and Inventory.find(root, ask.args[2])
		if place and InventoryLayout.searching(place.item) then
			InventoryClient.ask("search", ask.args[1], ask.args[2])
		end
		scroll.other = 0
		draw()
	elseif ask.name == "want" then
		Habits.want(ask.args[1])
	elseif ask.name == "labels" then
		pickLabel(ask)
	elseif ask.name == "inspect" then
		inspect(ask.args[1], ask.args[2])
	elseif ask.name == "split" then
		local root, item = ask.args[1], ask.item
		if item then
			askHow("Split", item, Inventory.count(item) - 1, function(count)
				return InventoryMoves.split(InventoryClient.roots(), root, item, count)
			end)
		end
	elseif ask.name == "go" then
		if goTo then
			InventoryScreen.close()
			goTo(ask.args[1], ask.args[2])
		end
	elseif ask.name == "use" then
		Health.use(ask.args[1])
		InventoryScreen.close() -- it takes both hands and your eyes
	elseif ask.name == "tripwire" then
		Tripwires.set(ask.args[1])
		InventoryScreen.close()
	else
		InventoryClient.ask(ask.name, table.unpack(ask.args, 1, 5))
	end
end

-- Where the pointer is on the page.
local function mouse(): (number, number)
	local at = Pointer.at()
	return at.X + math.floor(pan), at.Y
end

-- What can be pressed on the page with your health at a point: what it does, in
-- which column it is and which of its things.
local function pressable(x: number, y: number): (Sheet.Action?, InventoryLayout.Column?, number?)
	local made, now = layout, ill
	if made and now then
		for _, name in { "worn", "other" } :: { InventoryLayout.Column } do
			local column = made.columns[name]
			local dx, dy = x - column.x, y - column.y
			if dx >= 0 and dy >= 0 and dx < column.w and dy < column.h then
				local action, index = Sheet.at(now.sheets[name], dx, dy)
				return action, name, index
			end
		end
	end
	return nil, nil, nil
end

-- The part of the body that medicine on the mouse is held over.
local function part(d: Drag): Zones.Zone?
	local made, def, now = layout, Items.get(d.item.id), ill
	local person = InventoryClient.person()
	if made == nil or now == nil or now.input.body == nil or def == nil or def.medical == nil then
		return nil
	elseif person == nil or d.root ~= person.uid then
		return nil -- only what you carry
	end
	local x, y = mouse()
	return HealthSheet.at(now.input, x - made.columns.worn.x, y - made.columns.worn.y)
end

local function plan(d: Drag): (InventoryMoves.Ask?, InventoryLayout.Drop?)
	local made = layout
	if made == nil then
		return nil, nil
	end
	local x, y = mouse()
	local over = InventoryLayout.tileAt(made, x, y)
	local drop = InventoryLayout.dropAt(made, d.item, d.turned, x, y)
	return InventoryMoves.drop(InventoryClient.roots(), d.root, d.item, over, drop), drop
end

-- The item on the mouse, and green or red where it would land.
local function showDrag(d: Drag)
	local made = layout :: InventoryLayout.Layout
	local x, y = mouse()
	local w, h = Inventory.size(d.item, d.turned)
	w, h = w * made.cell, h * made.cell
	ghost.Visible = true
	ghost.Position = UDim2.fromOffset(x - w / 2, y - h / 2)
	ghost.Size = UDim2.fromOffset(w, h)
	ghostView:draw({
		{
			x = 0,
			y = 0,
			w = w,
			h = h,
			picture = d.item.id,
			gun = Shown.of(d.item),
			pad = 12 / math.min(w, h),
			turned = d.turned,
		},
	})
	local now = part(d)
	if now ~= aimed then
		aimed = now
		draw()
	end
	local ask, drop = plan(d)
	hover.Visible = ask ~= nil and drop ~= nil
	if ask and drop then
		hover.BackgroundColor3 = colour(if ask.problem then Look.bad else Look.good)
		local zone, target = drop.zone, drop.target :: any
		if zone.slot then
			hover.Position = UDim2.fromOffset(zone.x, zone.y)
			hover.Size = UDim2.fromOffset(zone.w, zone.h)
		else
			hover.Position = UDim2.fromOffset(zone.x + target.x * made.cell, zone.y + target.y * made.cell)
			hover.Size = UDim2.fromOffset(math.min(w, zone.w), math.min(h, zone.h))
		end
	end
	drawTip(if ask and ask.problem then { { text = reason(ask), colour = Look.bad, bold = true } } else {})
end

-- Scrolls the column at `x`. Says whether there is one, and whether it moved.
local function roll(x: number, pixels: number): (boolean, boolean)
	local made = layout
	for name, column in if made then made.columns else {} :: never do
		if made and x >= column.x and x < column.x + column.w then
			local before = scroll[name]
			scroll[name] = math.clamp(before + pixels, 0, math.max(0, made.content[name] - column.h))
			return true, scroll[name] ~= before
		end
	end
	return false, false
end

-- Something carried to the upper or lower end of a column scrolls it, once it
-- stays there for a moment: not when it is only picked up there.
local function edge(x: number, y: number, dt: number): boolean
	local made = layout
	for _, column in if made then made.columns else {} :: never do
		if x >= column.x and x < column.x + column.w then
			local pull = Zoom.pull(y - column.y, column.h)
			waits = if pull == 0 then 0 else waits + dt
			if waits > ROLLS then
				local _, moved = roll(x, pull * PULL * dt)
				return moved
			end
			return false
		end
	end
	waits = 0
	return false
end

local function stopDrag()
	drag, aimed, waits = nil, nil, 0
	ghost.Visible = false
	ghostView:draw({})
	hover.Visible = false
	drawTip({})
end

local function closeMenu()
	menu = nil
	drawMenu()
end

-- What ctrl and a click do.
local function quick(tile: InventoryLayout.Tile): InventoryMoves.Ask?
	local person, first = InventoryClient.person(), others()[1]
	return person
		and InventoryMoves.quick(
			InventoryClient.roots(),
			person.uid,
			tile.root,
			tile.item,
			first and first.uid
		)
end

local function openMenu(tile: InventoryLayout.Tile)
	local person, def = InventoryClient.person(), Items.get(tile.item.id)
	if person == nil or def == nil then
		return
	end
	-- Without a ctrl key this is the way to put something away.
	local away = if tile.root == person.uid and not tile.hidden then quick(tile) else nil
	local list = InventoryMoves.choices(
		InventoryClient.roots(),
		person.uid,
		tile.root,
		tile.item,
		tile.hidden,
		away,
		Habits.wants(tile.item.id)
	)
	local why: { string? } = {}
	for i, choice in list do
		why[i] = if choice.ask.problem then reason(choice.ask) else nil
	end
	local at = Pointer.at()
	menuAt = { x = tile.x - math.floor(pan), y = tile.y, w = tile.w, h = tile.h }
	menu = {
		name = if tile.hidden then "Not examined yet" else def.short,
		choices = list,
		why = why,
		x = at.X,
		y = at.Y,
		item = menuAt,
	}
	drawMenu()
end

-- Two clicks on one thing: what most people want to do with it.
local function twice(tile: InventoryLayout.Tile)
	local def = Items.get(tile.item.id)
	if tile.hidden then
		InventoryClient.ask("examine", tile.root, tile.item.uid)
	elseif def and def.grids and not tile.slot then
		send({ name = "open", args = { tile.root, tile.item.uid } })
	else
		inspect(tile.root, tile.item.uid)
	end
end

local function under(): InventoryLayout.Tile?
	local made = layout
	return if made then InventoryLayout.tileAt(made, mouse()) else nil
end

local function endSplit(yes: boolean)
	local now = splitter
	splitter = nil
	drawSplitter()
	if now and yes then
		send(now.act(now.count))
	end
end

local function inside(box: InspectLayout.Box, at: Vector2): boolean
	return at.X >= box.x and at.Y >= box.y and at.X < box.x + box.w and at.Y < box.y + box.h
end

local function tip(tile: InventoryLayout.Tile): { Words }
	local def = Items.get(tile.item.id)
	if tile.hidden or def == nil then
		return { { text = "Not examined yet" } }
	end
	local lines: { Words } = { { text = def.name, bold = true } }
	local facts = InspectLayout.facts(tile.item)
	local first = facts[1]
	if first and first.name ~= "Weight" and not def.gun then
		table.insert(lines, { text = `{first.name}: {first.value}`, colour = Look.dim })
	end
	table.insert(lines, { text = string.format("%.2f kg", Inventory.weight(tile.item)), colour = Look.dim })
	local progress = ProgressClient.get()
	for _, need in if progress then Needs.lines(progress, tile.item) else {} do
		table.insert(lines, { text = need, colour = Look.amber })
	end
	local new = newKind(def.id)
	if new then
		table.insert(lines, { text = new, colour = Look.amber })
	end
	return lines
end

-- What lies over the page takes a press first. True when it did.
local function pressOver(how: Pointer.Press): boolean
	local at = Pointer.at()
	local split = splitter
	if split then
		local action = Sheet.at(splitSheet, at.X, at.Y)
		if action == nil then
			return true
		elseif action.name == "slide" and track then
			split.count = SplitLayout.at(track, at.X, split.most)
			held = if how == "tap" then nil else { what = "slider", at = at }
			drawSplitter()
		elseif action.name == "splitBy" then
			split.count = math.clamp(split.count + action.arg, 1, split.most)
			drawSplitter()
		else
			endSplit(action.name == "splitYes")
		end
		return true
	end
	local action = Sheet.at(menuSheet, at.X, at.Y)
	local on, box = menu, menuBox
	if on then
		local within = box and inside(box, at)
		if within and action == nil then
			return true -- its name
		end
		local choice = action and on.choices[action.arg]
		closeMenu()
		if choice then
			MenuSounds.play("menu/click")
			send(choice.ask)
			return true
		end
	end
	local out = closerOut
	if out and inside(out.window, at) then
		action = Sheet.at(out.sheet, at.X, at.Y)
		if action then
			closer = nil
			drawCloser()
		elseif inside(out.strip, at) then
			held = { what = "window", at = at }
		elseif inside(out.stage, at) then
			held = { what = "item", at = at }
		end
		return true
	end
	return false
end

local function press(more: boolean, how: Pointer.Press)
	local made, person = layout, InventoryClient.person()
	if made == nil or person == nil then
		return
	end
	if pressOver(how) then
		return
	end
	local x, y = mouse()
	local action = Sheet.at(fixed, x, y)
	if action == nil then
		action = pressable(x, y)
	end
	if action and tab == "Map" and not more and MapPage.press(action, x, y) then
		draw()
	elseif action and not more then
		if action.name == "tab" and action.arg == "Sets" then
			if goTo then
				InventoryScreen.close()
				goTo("sets")
			end
		elseif action.name == "tab" then
			if action.arg == "Map" then
				MenuSounds.play("loot/bag_open", 0.3)
				MapPage.look()
			end
			tab = action.arg
			scroll.worn, scroll.other = 0, 0
			draw()
		elseif action.name == "treat" then
			Net.event("Injuries"):FireServer(action.arg)
		elseif action.name == "treatBest" or action.name == "treatZone" then
			local best = Health.remedy(action.arg)
			if best and action.arg == nil then
				Health.treat() -- and then the next wound
				InventoryScreen.close()
			elseif best then
				Health.use(best.uid, action.arg)
				InventoryScreen.close()
			else
				local body = Health.body()
				tell(if body then Care.none(body, action.arg) else Reasons("remedy"))
			end
		elseif action.name == "useItem" then
			Health.use(action.arg)
			InventoryScreen.close()
		elseif action.name == "passItem" then
			for _, tile in made.tiles do
				if tile.item.uid == action.arg then
					MenuSounds.play("menu/click")
					send(quick(tile))
					break
				end
			end
		end
		if action.name == "go" and goTo then
			InventoryScreen.close()
			goTo(action.arg)
		end
		return
	end
	local closing = InventoryLayout.closerAt(made, x, y)
	if closing then
		MenuSounds.play("menu/click")
		shut(closing)
		draw()
		return
	end
	if InventoryLayout.emptiesAt(made, x, y) then
		local ask = InventoryMoves.empty(InventoryClient.roots(), person.uid)
		if ask then
			MenuSounds.play("menu/click")
			if ask.problem then
				tell(reason(ask)) -- what fits goes all the same
				ask.problem = nil
			end
			send(ask)
		end
		return
	end
	local seek = InventoryLayout.seekerAt(made, x, y)
	if seek then
		MenuSounds.play("menu/click")
		InventoryClient.ask("search", seek.root, seek.uid)
		return
	end
	local tile = InventoryLayout.tileAt(made, x, y)
	if tile == nil then
		return
	end
	if more or how == "tap" then
		openMenu(tile)
	elseif string.sub(tile.item.uid, 1, 1) == Foresee.NEW then
		return -- half of a stack the server hasn't named yet
	elseif UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) then
		gliding = { root = tile.root, done = { [tile.item.uid] = true } }
		send(quick(tile))
	elseif UserInputService:IsKeyDown(Enum.KeyCode.LeftAlt) then
		if not tile.hidden then
			send(InventoryMoves.equip(InventoryClient.roots(), person.uid, tile.root, tile.item))
		end
	else
		drag = {
			root = tile.root,
			item = tile.item,
			turned = tile.turned,
			some = UserInputService:IsKeyDown(Enum.KeyCode.LeftShift)
				or UserInputService:IsGamepadButtonDown(Enum.UserInputType.Gamepad1, Enum.KeyCode.ButtonL1),
			startX = x,
			startY = y,
			-- A finger that stayed has it in the hand already.
			moving = how == "hold",
			by = Pointer.kind(),
		}
		if how == "hold" then
			draw()
		end
	end
end

local function release()
	held, gliding = nil, nil
	local d = drag
	if d and d.moving then
		local ask, at = plan(d), part(d)
		local x = mouse()
		stopDrag()
		if at then
			Health.use(d.item.uid, at)
			InventoryScreen.close()
			return
		elseif ask then
			local most = InventoryMoves.most(d.item, under())
			if d.some and most > 1 and ask.problem == nil then
				askHow(if ask.name == "load" then "Load" else "Move", d.item, most, function(count)
					local again = table.clone(ask)
					again.args = table.clone(ask.args)
					again.args[if ask.name == "load" then 4 else 5] = count
					return again
				end)
			else
				send(ask)
			end
		elseif layout and x < layout.columns.worn.x - 20 then
			-- Thrown off the left edge: onto the ground.
			local person = InventoryClient.person()
			if person and d.root == person.uid then
				InventoryClient.ask("drop", d.item.uid)
			end
		end
		draw()
	else
		stopDrag()
		if d and InventoryLayout.searching(d.item) then
			clicked = nil
			InventoryClient.ask("search", d.root, d.item.uid) -- only a click on it
		elseif d then
			local before, now = clicked, os.clock()
			clicked = { uid = d.item.uid, at = now }
			local tile = under()
			if before and before.uid == d.item.uid and now - before.at < DOUBLE and tile then
				clicked = nil
				twice(tile)
			end
		end
	end
end

-- Watches the things in reach and lets go of the rest.
local function lookAround()
	local now: { string } = {}
	local near = Interact.nearby()
	for i, part in near do
		if part:GetAttribute("Root") == wanted then
			table.insert(near, 1, table.remove(near, i) :: BasePart)
			break
		end
	end
	for _, part in near do
		local uid = part:GetAttribute("Root")
		-- Standing next to a cupboard doesn't open it.
		local shut = Containers.shut(part) and InventoryClient.roots()[uid :: any] == nil
		if type(uid) == "string" and #now < 6 and not shut then
			table.insert(now, uid)
		end
	end
	local before = looking
	looking = now
	for _, uid in before do
		if table.find(now, uid) == nil then
			InventoryClient.leave(uid)
		end
	end
	for _, uid in now do
		if InventoryClient.roots()[uid] == nil then
			InventoryClient.ask("look", uid)
		end
	end
	if table.concat(before, " ") ~= table.concat(now, " ") then
		draw()
	end
end

-- `at` is what they want to look into, if anything.
-- `on` is the tab it opens with.
function InventoryScreen.open(at: BasePart?, on: string?)
	if open or Input.over() or InventoryClient.person() == nil then
		return
	end
	local uid = at and at:GetAttribute("Root")
	wanted = if type(uid) == "string" then uid else nil
	open, tab = true, if on == "Health" or on == "Map" then on else "Gear"
	MenuSounds.play("loot/bag_open", 0.3)
	gui.Enabled, below[1].Enabled = true, true
	UserInputService.MouseIconEnabled = Pointer.kind() == "mouse"
	Input.setMenu(true)
	scroll.worn, scroll.carried, scroll.other = 0, 0, 0
	table.clear(opened)
	table.clear(known)
	pan = math.huge -- on a phone first what you carry and what lies next to it
	lookedAt = os.clock()
	lookAround()
	draw()
end

function InventoryScreen.close()
	if not open then
		return
	end
	open = false
	Interact.stop()
	MenuSounds.play("loot/bag_close", 0.3)
	gui.Enabled, below[1].Enabled = false, false
	UserInputService.MouseIconEnabled = false
	Input.setMenu(false)
	stopDrag()
	closeMenu()
	over, closer, splitter, held, rested = nil, nil, nil, nil, nil
	gliding = nil
	drawCloser()
	drawSplitter()
	fixedView:draw(fixed) -- the mouse is on nothing any more
	InventoryClient.ask("stop")
	for _, uid in looking do
		InventoryClient.leave(uid)
	end
	looking = {}
end

local function build()
	gui = Own.screen("Inventory", 12)
	for i, name in { "InventoryGround", "InventorySoldier" } do
		below[i] = Own.screen(name, 9 + i)
		local layer = box(below[i], 0, 0, 0, 0, Look.back)
		layer.Size = UDim2.fromScale(1, 1)
		layer.BackgroundTransparency = 1
		layers[i] = layer
	end
	below[1].Enabled = false
	gui.Enabled = false
	-- A first-person camera holds the mouse unless a modal button is showing.
	local back = Instance.new("TextButton")
	back.Modal = true
	back.Text = ""
	back.AutoButtonColor = false
	back.Size = UDim2.fromScale(1, 1)
	back.BackgroundTransparency = 1
	back.BorderSizePixel = 0
	back.Parent = gui
	page = Instance.new("Frame")
	page.BackgroundTransparency = 1
	page.Size = UDim2.fromScale(1, 1)
	page.ZIndex = 2
	page.Parent = gui
	backView = SheetView.new(layers[1])
	mirror = Mirror.new(layers[2])
	for _, name in { "worn", "carried", "other" } :: { InventoryLayout.Column } do
		local frame = box(page, 0, 0, 0, 0, Look.back)
		frame.BackgroundTransparency = 1
		frame.ClipsDescendants = true
		frame.ZIndex = 2
		parts[name] = { frame = frame, view = SheetView.new(frame) }
	end
	local front = box(page, 0, 0, 0, 0, Look.back)
	front.Size = UDim2.fromScale(1, 1)
	front.BackgroundTransparency = 1
	front.ZIndex = 3
	fixedView = SheetView.new(front)
	hover = box(page, 0, 0, 0, 0, Look.good)
	hover.BackgroundTransparency = 0.6
	hover.ZIndex = 4
	hover.Visible = false
	local glint = box(page, 0, 0, 0, 0, Look.bone)
	glint.ZIndex, glint.Visible = 4, false
	local place = box(page, 0, 0, 0, 0, Look.line)
	place.BackgroundTransparency, place.ClipsDescendants = 0.35, true
	place.ZIndex, place.Visible = 4, false
	local dark = box(place, 0, 0, 0, 0, Look.back)
	dark.BackgroundTransparency = 0.25
	local glass = box(place, 0, 0, 0, 0, Look.bone)
	glass.AnchorPoint, glass.BackgroundTransparency, glass.ZIndex = Vector2.new(0.5, 0.5), 1, 2
	local round = Instance.new("UICorner")
	round.CornerRadius = UDim.new(0.5, 0)
	round.Parent = glass
	local rim = Instance.new("UIStroke")
	rim.Color, rim.Thickness = colour(Look.bone), 2
	rim.Parent = glass
	local grip = box(glass, 0, 0, 0, 0, Look.bone)
	grip.AnchorPoint, grip.Rotation = Vector2.new(0.5, 0.5), 45
	grip.Position, grip.Size = UDim2.fromScale(1.08, 1.08), UDim2.new(0.62, 0, 0, 3)
	seeker = { frame = place, glass = glass, dark = dark, glint = glint }
	ghost = box(page, 0, 0, 0, 0, Look.bone)
	ghost.BackgroundTransparency = 0.7
	ghost.ZIndex = 5
	ghostView = SheetView.new(ghost)
	ghost.Visible = false
	local function layer(z: number): Frame
		local frame = Instance.new("Frame")
		frame.BackgroundTransparency = 1
		frame.Size = UDim2.fromScale(1, 1)
		frame.ZIndex = z
		frame.Parent = gui
		return frame
	end
	closerView = SheetView.new(layer(7))
	table3d = Turntable.new(layer(8))
	menuView = SheetView.new(layer(9))
	splitView = SheetView.new(layer(10))
	tipView = SheetView.new(layer(11))
	notice = Instance.new("TextLabel")
	notice.BackgroundTransparency = 1
	notice.FontFace = FONT
	notice.TextSize = 26
	notice.TextColor3 = colour(Look.bad)
	notice.TextYAlignment = Enum.TextYAlignment.Bottom
	notice.Size = UDim2.new(1, 0, 1, -72) -- above the strip at the foot
	notice.ZIndex = 12
	notice.Parent = gui
end

-- While it is open in the lobby: where on the screen your soldier has to stand.
function InventoryScreen.soldier(): Set.Shot?
	local made = layout
	if not open or made == nil or mirror.frame.Visible or tab == "Map" then
		return nil
	end
	local size, at = extent(), made.soldier
	local wounds = tab == "Health"
	return {
		x = (at.x + at.w / 2 - math.floor(pan)) / size.X,
		top = (at.y + at.h * (if wounds then HealthSheet.TOP else 0.14)) / size.Y,
		bottom = (at.y + at.h * (if wounds then HealthSheet.BOTTOM else 0.95)) / size.Y,
		field = 32,
		turn = if wounds then 0 else -8, -- the lines to the body fit from the front
		tip = -11,
	}
end

-- Whether any tab of it lies over everything, also the map, where nobody stands.
function InventoryScreen.isOpen(): boolean
	return open and layout ~= nil
end

-- In the lobby: what the last raid left, and how fast it heals.
function InventoryScreen.hurt(state: Injuries.State, speed: number)
	injuries = { state = state, speed = speed }
	draw()
end

-- For the names of the lobby's pages along the bottom: `go` opens one.
function InventoryScreen.pages(go: (page: string, uid: string?) -> (), notes: () -> { [string]: string })
	goTo, waiting = go, notes
end

-- Everything that lies over the page, once a frame.
local function overlays(dt: number)
	local at, now = Pointer.at(), held
	if now then
		local by = at - now.at
		now.at = at
		local split, close = splitter, closer
		if now.what == "slider" and split and track then
			split.count = SplitLayout.at(track, at.X, split.most)
		elseif now.what == "window" and close and closerOut then
			close.x, close.y = closerOut.window.x + by.X, closerOut.window.y + by.Y
		elseif now.what == "item" then
			table3d:turn(by)
		end
	end
	if splitter then
		drawSplitter()
	end
	if menu then
		drawMenu()
	end
	if closer then
		drawCloser()
		table3d:follow(dt)
	end
	-- A bar on a magazine goes away a moment after the last round.
	for _, seen in rounds do
		local since = os.clock() - seen.at
		if since > BUSY and since < BUSY + dt * 2 then
			draw()
			break
		end
	end
	if drag then
		rested = nil
		return
	end
	-- What it is called, for a mouse that stays on it.
	local out = closerOut
	local free = splitter == nil and menu == nil and not (out and inside(out.window, at))
	local tile = if free and Pointer.kind() ~= "touch" then under() else nil
	if tile then
		Pointer.over()
	end
	local before = rested
	if tile == nil then
		rested = nil
	elseif before == nil or before.uid ~= tile.item.uid then
		rested = { uid = tile.item.uid, since = os.clock() }
	end
	local seen = rested
	drawTip(if tile and seen and os.clock() - seen.since > REST then tip(tile) else {})
end

function InventoryScreen.start()
	build()
	Input.onPressed("inventory", function()
		if open then
			InventoryScreen.close()
		elseif goTo then
			goTo("stash") -- closes the page it would lie over
		else
			InventoryScreen.open()
		end
	end)
	MapPage.start(function()
		if open and tab == "Map" then
			draw()
		end
	end)
	Input.onPressed("map", function()
		if open and tab == "Map" then
			InventoryScreen.close()
		elseif MapPage.chart() then
			InventoryScreen.open()
			tab = "Map"
			MapPage.look()
			draw()
		end
	end)
	-- Off with the backpack before a fight. Twice, so nobody loses it by mistake.
	local dropAsked = 0
	Input.onPressed("dropPack", function()
		local person = InventoryClient.person()
		local pack = person and person.parts and person.parts.backpack
		if pack == nil then
			return
		elseif os.clock() - dropAsked < TWICE then
			dropAsked = 0
			InventoryClient.ask("drop", pack.uid)
		else
			dropAsked = os.clock()
			Said.say("Press it twice to drop your backpack")
		end
	end)
	Interact.onSearch(function(at)
		InventoryScreen.open(at)
	end)
	InventoryClient.onChanged(function()
		countRounds()
		draw()
	end)
	Habits.onChanged(draw)
	Health.onChange(draw)
	InventoryClient.onRefused(function(name, why)
		if open then
			say(why)
		elseif name == "take" or name == "pick" then
			Said.say(Reasons(if why == "space" then "packed" else why))
		end
	end)
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(draw)
	Pointer.onPressed(function(more, how)
		if open then
			press(more, how)
		end
	end)
	Pointer.onReleased(function()
		if open then
			release()
		end
	end)
	Pointer.onTurned(function()
		if drag then
			drag.turned = not drag.turned
		elseif open and splitter == nil then
			local tile = under()
			send(tile and quick(tile))
		end
	end)
	-- In the lobby LobbyScreen turns the pages.
	Pointer.onFlipped(function(by)
		if open and splitter == nil and InventoryClient.stash() == nil then
			local now = table.find(TABS, tab) or 1
			tab = TABS[(now - 1 + by) % #TABS + 1]
			scroll.worn, scroll.other = 0, 0
			draw()
		end
	end)
	Pointer.onBack(function()
		if splitter then
			endSplit(false)
		elseif menu then
			closeMenu()
		elseif closer then
			closer = nil
			drawCloser()
		else
			InventoryScreen.close()
		end
	end)
	Pointer.onMoved(function(by)
		local out = closerOut
		if open and out and inside(out.stage, Pointer.at()) then
			table3d:turn(-by) -- a swipe or the right stick, over the item
		elseif open and tab == "Map" and MapPage.push(by) then
			draw()
		elseif open and layout then
			pan += by.X
			draw()
		end
	end)
	UserInputService.InputBegan:Connect(function(input)
		if not open or UserInputService:GetFocusedTextBox() then
			return
		end
		local code = input.KeyCode
		if splitter then
			if code == Enum.KeyCode.Return or code == Enum.KeyCode.KeypadEnter then
				endSplit(true)
			end
		elseif code == Enum.KeyCode.R and drag then
			drag.turned = not drag.turned
		elseif code == Enum.KeyCode.Delete then
			local tile, person = under(), InventoryClient.person()
			if tile and person and tile.root == person.uid and InventoryClient.stash() == nil then
				InventoryClient.ask("drop", tile.item.uid)
			end
		elseif input.UserInputType == Enum.UserInputType.MouseButton3 then
			local tile = under()
			if tile and not tile.hidden then
				inspect(tile.root, tile.item.uid)
			end
		elseif layout then
			local key = QUICK[code]
			local tile = key and under()
			if key and tile and not tile.hidden and Quick.can(tile.item.id) then
				Habits.setKey(key, tile.item.id)
			end
		end
	end)
	Pointer.onScrolled(function(pixels)
		local made = layout
		if not open or made == nil then
			return false
		end
		local split, out = splitter, closerOut
		if split then
			split.count = math.clamp(split.count + (if pixels > 0 then -1 else 1), 1, split.most)
			drawSplitter()
			return true
		elseif out and inside(out.stage, Pointer.at()) then
			if Pointer.kind() == "mouse" then
				table3d:near(pixels)
				return true
			end
			return false -- a finger or a stick turns it
		end
		local x, y = mouse()
		if tab == "Map" and MapPage.closer(pixels, x, y) then
			draw()
			return true
		elseif roll(x, pixels) then
			closeMenu()
			draw()
			return true
		end
		return false
	end)
	RunService.RenderStepped:Connect(function(dt)
		if not open then
			if InventoryClient.stash() == nil and InventoryClient.person() then
				mirror:rest()
			else
				mirror.frame.Visible = false
			end
			return
		end
		notice.Visible = os.clock() < noticeUntil
		seek()
		if mirror.frame.Visible then
			mirror:refresh()
		end
		if os.clock() - lookedAt > LOOK_AGAIN then
			lookedAt = os.clock()
			lookAround()
		end
		if drag and drag.by ~= Pointer.kind() then
			stopDrag() -- the mouse was let go of for something else
			draw()
		end
		local d, going = drag, gliding
		if going and not UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) then
			gliding = nil
		elseif going then
			local tile = under()
			if tile and tile.root == going.root and not tile.slot and not going.done[tile.item.uid] then
				going.done[tile.item.uid] = true
				local ask = quick(tile)
				if ask and ask.problem == nil then
					send(ask)
				end
			end
		end
		overlays(dt)
		local above = splitter ~= nil
			or menu ~= nil
			or closerOut ~= nil and inside(closerOut.window, Pointer.at())
		local _, now = Sheet.at(fixed, mouse())
		now = if above then nil else now
		if now ~= over then
			over = now
			fixedView:draw(fixed, over)
		end
		-- To the edge with something, or with nothing but the mouse.
		local still = menu == nil and splitter == nil and held == nil
		if still and (if d then d.moving else Pointer.kind() == "mouse") then
			local size = gui.AbsoluteSize
			local pull = Zoom.pull(Pointer.at().X, size.X)
			local to = Zoom.keep(pan + pull * PULL * dt, page.Size.X.Offset, size.X)
			if to ~= pan then
				pan = to
				draw()
			end
		end
		if ill then
			local _, column, index = pressable(mouse())
			column = if above then nil else column
			for _, name in { "worn", "other" } :: { InventoryLayout.Column } do
				local on = if column == name and not (d and d.moving) then index else nil
				if on ~= pointed[name] then
					pointed[name] = on
					parts[name].view:draw(ill.sheets[name], on)
				end
			end
		end
		if d then
			local x, y = mouse()
			if not d.moving and math.abs(x - d.startX) + math.abs(y - d.startY) > START_DRAG then
				d.moving = true
				draw()
			end
			if d.moving then
				if edge(x, y, dt) then
					draw()
				end
				showDrag(d)
			end
		end
	end)
end

return InventoryScreen
