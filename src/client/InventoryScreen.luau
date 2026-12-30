--!strict
-- The inventory screen. Shared/Menu/InventoryLayout decides where everything
-- goes and InventoryMoves what an action means; this file only draws boxes and
-- listens to the mouse, a finger or a controller (Pointer).
--
-- Drag to move · R turns · Shift-drag takes half · Ctrl-click moves quickly ·
-- right click for more · 4 to 9 put what is under the mouse on that key.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Body = require(ReplicatedStorage.Shared.Health.Body)
local Containers = require("./Containers")
local DetailsLayout = require(ReplicatedStorage.Shared.Menu.DetailsLayout)
local Furniture = require(ReplicatedStorage.Shared.Map.Containers)
local Habits = require("./Habits")
local Health = require("./Health")
local HealthSheet = require(ReplicatedStorage.Shared.Menu.HealthSheet)
local Injuries = require(ReplicatedStorage.Shared.Health.Injuries)
local Input = require("./Input")
local Interact = require("./Interact")
local Inventory = require(ReplicatedStorage.Shared.Inventory)
local InventoryClient = require("./InventoryClient")
local InventoryLayout = require(ReplicatedStorage.Shared.Menu.InventoryLayout)
local InventoryMoves = require(ReplicatedStorage.Shared.Menu.InventoryMoves)
local InventorySheet = require(ReplicatedStorage.Shared.Menu.InventorySheet)
local Items = require(ReplicatedStorage.Shared.Items)
local LootRoll = require(ReplicatedStorage.Shared.Inventory.LootRoll)
local MapPage = require("./MapPage")
local Look = require(ReplicatedStorage.Shared.Menu.Look)
local MenuSounds = require("./MenuSounds")
local Mirror = require("./Mirror")
local Needs = require(ReplicatedStorage.Shared.Progress.Needs)
local Net = require(ReplicatedStorage.Shared.Net)
local Own = require("./Own")
local Pictures = require(ReplicatedStorage.Shared.Items.Pictures)
local Uses = require(ReplicatedStorage.Shared.Items.Uses)
local Pointer = require("./Pointer")
local ProgressClient = require("./ProgressClient")
local Quick = require(ReplicatedStorage.Shared.Inventory.Quick)
local Search = require(ReplicatedStorage.Shared.Inventory.Search)
local Set = require(ReplicatedStorage.Shared.Menu.Set)
local Sheet = require(ReplicatedStorage.Shared.Menu.Sheet)
local SheetView = require("./SheetView")
local Stamina = require(ReplicatedStorage.Shared.Stamina)
local Style = require(ReplicatedStorage.Shared.Menu.Style)
local Treat = require(ReplicatedStorage.Shared.Health.Treat)
local Tripwires = require("./Tripwires")
local Zones = require(ReplicatedStorage.Shared.Health.Zones)
local Zoom = require(ReplicatedStorage.Shared.Menu.Zoom)

type Drag = {
	root: string,
	item: Items.Item,
	turned: boolean,
	half: boolean,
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
local PULL = 700 -- pixels per second a page moves with something carried to its edge
local ROW, WIDE = 42, 280 -- a line of the menu, at the full size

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
local fixedView: SheetView.SheetView
local fixed: Sheet.Sheet = {}
local over: number? = nil -- what the mouse is on, of the fixed things
local parts: { [InventoryLayout.Column]: { frame: Frame, view: SheetView.SheetView } } = {} :: any
local mirror: Mirror.Mirror
local goTo: ((page: string) -> ())? = nil
local filter: LootRoll.Sort? = nil
local hover: Frame
local seeker: Seeker
local ghost: Frame
local menu: Frame
local choices: { { choice: InventoryMoves.Choice, label: TextLabel } } = {}
local notice: TextLabel
local layout: InventoryLayout.Layout? = nil
local scroll: { [InventoryLayout.Column]: number } = { worn = 0, carried = 0, other = 0 }
local drag: Drag? = nil
local known: { [string]: Items.Item } = {} -- what was searched, as it was before
local found: { uid: string, at: number }? = nil -- the last thing that turned up
local aimed: Zones.Zone? = nil -- medicine is held over it
local looking: { string } = {}
local opened: { { root: string, bag: string } } = {} -- bags and cases that are looked into
local closer: { root: string, uid: string }? = nil -- the item whose details are open
local closerView: SheetView.SheetView
local lookedAt = 0
local noticeUntil = 0
local open = false
local tab: "Gear" | "Health" | "Map" = "Gear"
local injuries: { state: Injuries.State, speed: number }? = nil -- in the lobby
local ill: { input: HealthSheet.Input, sheets: { [InventoryLayout.Column]: Sheet.Sheet } }? = nil -- what is drawn of it
local pointed: { [InventoryLayout.Column]: number? } = {} -- and what the mouse is on there

local WHY: { [string]: string } = {
	space = "No room there",
	clash = "Something you wear is in the way",
	slot = "Doesn't go there",
	kind = "This case is for other things",
	home = "A case with something in it stays in the stash",
	inside = "A bag can't go inside itself",
	armor = "Doesn't fit over the armor you're wearing",
	caliber = "Wrong caliber",
	full = "Already full",
	gone = "It's gone",
	class = "Too big for this gun",
	covered = "Another part covers that place",
	blocked = "Another part is in the way",
	room = "No room left on that rail",
	needs = "Needs another part first",
	remedy = "Nothing you carry helps there",
	tidy = "Too full to put in order",
	bench = "Only at the workbench in the hideout",
}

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

local function picture(parent: Instance, item: Items.Item, w: number, h: number, turned: boolean)
	local id = Pictures[item.id]
	if id == nil then
		return
	end
	local image = Instance.new("ImageLabel")
	image.BackgroundTransparency = 1
	image.Image = id
	image.ScaleType = Enum.ScaleType.Fit
	image.AnchorPoint = Vector2.new(0.5, 0.5)
	image.Position = UDim2.fromScale(0.5, 0.5)
	-- A turned item shows its picture turned.
	image.Size = if turned then UDim2.fromOffset(h - 12, w - 12) else UDim2.fromOffset(w - 12, h - 12)
	image.Rotation = if turned then -90 else 0
	image.Parent = parent
end

-- What the third column shows.
local function others(): { Items.Item }
	local list = {}
	-- In the lobby the stash is always there.
	for _, root in InventoryClient.roots() do
		if string.sub(root.id, 1, 6) == "@stash" then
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
		if string.sub(root.id, 1, 6) == "@stash" then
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

-- What you carry that helps most, or helps this part of the body.
local function remedy(zone: Zones.Zone?): Items.Item?
	local person, body = InventoryClient.person(), Health.body()
	if person == nil or body == nil then
		return nil
	end
	local list: { Treat.Choice } = {}
	Inventory.walk(person, function(item)
		local def = Items.get(item.id)
		if def and def.medical then
			table.insert(list, { medical = def.medical, item = item })
		end
		return false
	end)
	local choice = Treat.pick(body, list, zone)
	return if choice then choice.item else nil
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

-- The closer look at one item, over everything else.
local function drawCloser()
	local size = gui.AbsoluteSize
	local root = closer and InventoryClient.roots()[closer.root]
	local place = closer and root and Inventory.find(root, closer.uid)
	local progress = ProgressClient.get()
	if place == nil then
		closer = nil
	end
	local needs = if place and progress then Needs.lines(progress, place.item) else {}
	for _, line in if place then Habits.wantedLines(place.item.id) else {} do
		table.insert(needs, line)
	end
	closerView:draw(if place
		then DetailsLayout.solve({
			width = size.X,
			height = size.Y,
			scale = Zoom.scale(size.X, size.Y),
			id = place.item.id,
			facts = DetailsLayout.facts(place.item),
			needs = needs,
			uses = Uses.lines(place.item.id),
		})
		else {})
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
	seeker.frame.Visible = finding ~= nil and lay(seeker.frame, made.columns.other, finding)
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

local function draw()
	local person = InventoryClient.person()
	if not open then
		return
	end
	if person == nil then
		InventoryScreen.close()
		return
	end
	local size = gui.AbsoluteSize
	local scale = Zoom.scale(size.X, size.Y)
	local least = if tab == "Health" then HealthSheet.LEAST else 1920
	local wide = math.max(size.X, math.floor(least * scale + 0.5))
	pan = Zoom.keep(pan, wide, size.X)
	page.Size = UDim2.fromOffset(wide, size.Y)
	page.Position = UDim2.fromOffset(-math.floor(pan), 0)
	local around, cash = others(), money()
	local chart = MapPage.chart()
	if tab == "Map" and chart == nil then
		tab = "Gear"
	end
	local wounds = tab == "Health"
	local inside = false
	for _, root in around do
		inside = inside or Furniture.holds(root.id)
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
	for _, root in around do
		local new = known[root.uid] and Search.found(known[root.uid], root)
		if new then
			found = { uid = new.uid, at = os.clock() }
		end
		known[root.uid] = root
	end
	local health: HealthSheet.Input? = nil
	if wounds then
		local best = if cash then nil else remedy()
		local def = best and Items.get(best.id)
		health = {
			w = made.columns.worn.w,
			h = made.columns.worn.h,
			s = scale,
			body = if cash then nil else Health.body(),
			best = if def then def.short else nil,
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
		width = wide,
		height = size.Y,
		money = cash,
		meters = meters(person, cash ~= nil),
		filter = if cash then filter else nil,
		stash = if cash then around[1].uid else nil,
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
	return WHY[why] or "That didn't work"
end

local function say(why: string)
	notice.Text = InventoryScreen.why(why)
	noticeUntil = os.clock() + 2
end

local function send(ask: InventoryMoves.Ask?)
	if ask == nil then
		return
	elseif ask.problem then
		say(ask.problem)
	elseif ask.name == "open" then
		-- The newest stands on top.
		shut(ask.args[2])
		table.insert(opened, { root = ask.args[1], bag = ask.args[2] })
		scroll.other = 0
		draw()
	elseif ask.name == "details" then
		closer = { root = ask.args[1], uid = ask.args[2] }
		draw()
	elseif ask.name == "want" then
		Habits.want(ask.args[1])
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

local function count(d: Drag): number?
	local all = Inventory.count(d.item)
	return if d.half and all > 1 then all // 2 else nil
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
	return InventoryMoves.drop(InventoryClient.roots(), d.root, d.item, over, drop, count(d)), drop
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
	ghost:ClearAllChildren()
	picture(ghost, d.item, w, h, d.turned)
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
end

local function stopDrag()
	drag, aimed = nil, nil
	ghost.Visible = false
	hover.Visible = false
end

local function closeMenu()
	menu.Visible = false
	menu:ClearAllChildren()
	table.clear(choices)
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

local function openMenu(tile: InventoryLayout.Tile, x: number, y: number)
	closeMenu()
	local person, made = InventoryClient.person(), layout
	if person == nil or made == nil then
		return
	end
	local list = InventoryMoves.choices(
		InventoryClient.roots(),
		person.uid,
		tile.root,
		tile.item,
		tile.hidden,
		Habits.wants(tile.item.id)
	)
	-- Without a ctrl key this is the way to put something away.
	local away = if tile.root == person.uid and not tile.hidden then quick(tile) else nil
	if away then
		table.insert(list, 1, { label = "Put away", ask = away })
	end
	local row = math.floor(ROW * math.max(1, made.scale / Zoom.SMALLEST * 0.8))
	for i, choice in list do
		local button = Instance.new("TextLabel")
		button.Position = UDim2.fromOffset(0, (i - 1) * row)
		button.Size = UDim2.new(1, 0, 0, row)
		button.BackgroundColor3 = colour(Look.panel)
		button.BorderSizePixel = 0
		button.FontFace = FONT
		button.TextSize = math.floor(row * 0.6)
		button.TextColor3 = colour(Look.text)
		button.TextXAlignment = Enum.TextXAlignment.Left
		button.Text = `   {choice.label}`
		button.Parent = menu
		table.insert(choices, { choice = choice, label = button })
	end
	local wide = math.floor(WIDE * row / ROW)
	menu.Size = UDim2.fromOffset(wide, #list * row)
	menu.Position = UDim2.fromOffset(
		math.min(x, math.floor(pan) + gui.AbsoluteSize.X - wide - 4),
		math.max(0, math.min(y, gui.AbsoluteSize.Y - #list * row - 4))
	)
	menu.Visible = #list > 0
end

-- The line of the menu at a point.
local function chosen(x: number, y: number): number?
	local at, size = menu.Position, menu.Size
	local dx, dy = x - at.X.Offset, y - at.Y.Offset
	if not menu.Visible or dx < 0 or dy < 0 or dx >= size.X.Offset or dy >= size.Y.Offset then
		return nil
	end
	return math.floor(dy / (size.Y.Offset / #choices)) + 1
end

local function press(more: boolean, how: Pointer.Press)
	local made, person = layout, InventoryClient.person()
	if made == nil or person == nil then
		return
	end
	if closer then
		closer = nil
		draw()
		return
	end
	local x, y = mouse()
	local line = chosen(x, y)
	local picked = line and choices[line]
	closeMenu()
	if picked then
		MenuSounds.play("menu/click")
		send(picked.choice.ask)
		return
	end
	local action = Sheet.at(fixed, x, y)
	if action == nil then
		action = pressable(x, y)
	end
	if action and not more then
		if action.name == "tab" then
			MenuSounds.play(if action.arg == "Map" then "loot/bag_open" else "menu/click", 0.3)
			tab = action.arg
			scroll.worn, scroll.other = 0, 0
			draw()
		elseif action.name == "treat" then
			Net.event("Injuries"):FireServer()
		elseif action.name == "treatBest" or action.name == "treatZone" then
			local best = remedy(action.arg)
			if best then
				Health.use(best.uid, action.arg)
				InventoryScreen.close()
			else
				say("remedy")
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
		if action.name == "filter" then
			filter = action.arg
			draw()
		elseif action.name == "tidy" then
			InventoryClient.ask("tidy", action.arg)
		elseif action.name == "go" and goTo then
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
	local tile = InventoryLayout.tileAt(made, x, y)
	if tile == nil then
		return
	end
	if more or how == "tap" then
		openMenu(tile, x, y)
	elseif UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) then
		send(quick(tile))
	else
		drag = {
			root = tile.root,
			item = tile.item,
			turned = tile.turned,
			half = UserInputService:IsKeyDown(Enum.KeyCode.LeftShift)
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
			send(ask)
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
	end
end

-- Watches the things in reach and lets go of the rest.
local function lookAround()
	local now: { string } = {}
	for _, part in Interact.nearby() do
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

function InventoryScreen.open()
	if open or Input.over() or InventoryClient.person() == nil then
		return
	end
	open, tab = true, "Gear"
	MenuSounds.play("loot/bag_open", 0.3)
	gui.Enabled = true
	UserInputService.MouseIconEnabled = Pointer.kind() == "mouse"
	Input.setMenu(true)
	scroll.worn, scroll.carried, scroll.other = 0, 0, 0
	filter = nil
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
	gui.Enabled = false
	UserInputService.MouseIconEnabled = false
	Input.setMenu(false)
	stopDrag()
	closeMenu()
	over, closer = nil, nil
	drawCloser()
	fixedView:draw(fixed) -- the mouse is on nothing any more
	InventoryClient.ask("stop")
	for _, uid in looking do
		InventoryClient.leave(uid)
	end
	looking = {}
end

local function build()
	gui = Own.screen("Inventory", 10)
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
	local behind = box(page, 0, 0, 0, 0, Look.back)
	behind.Size = UDim2.fromScale(1, 1)
	behind.BackgroundTransparency = 1
	backView = SheetView.new(behind)
	mirror = Mirror.new(page)
	mirror.frame.ZIndex = 2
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
	ghost.Visible = false
	menu = box(page, 0, 0, 0, 0, Look.panel)
	local edge = Instance.new("UIStroke")
	edge.Color = colour(Look.line)
	edge.Parent = menu
	menu.Visible = false
	menu.ZIndex = 6
	local top = Instance.new("Frame")
	top.BackgroundTransparency = 1
	top.Size = UDim2.fromScale(1, 1)
	top.ZIndex = 7
	top.Parent = gui
	closerView = SheetView.new(top)
	notice = Instance.new("TextLabel")
	notice.BackgroundTransparency = 1
	notice.FontFace = FONT
	notice.TextSize = 26
	notice.TextColor3 = colour(Look.bad)
	notice.TextYAlignment = Enum.TextYAlignment.Bottom
	notice.Size = UDim2.new(1, 0, 1, -72) -- above the strip at the foot
	notice.ZIndex = 7
	notice.Parent = gui
end

-- While it is open in the lobby: where on the screen your soldier has to stand.
function InventoryScreen.soldier(): Set.Shot?
	local made = layout
	if not open or made == nil or mirror.frame.Visible or tab == "Map" then
		return nil
	end
	local size, at = gui.AbsoluteSize, made.soldier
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

-- In the lobby: what the last raid left, and how fast it heals.
function InventoryScreen.hurt(state: Injuries.State, speed: number)
	injuries = { state = state, speed = speed }
	draw()
end

-- The lobby's pages, for their names along the bottom: `go` opens one, "stash" this.
function InventoryScreen.pages(go: (page: string) -> ())
	goTo = go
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
	Input.onPressed("map", function()
		if open and tab == "Map" then
			InventoryScreen.close()
		elseif MapPage.chart() then
			InventoryScreen.open()
			tab = "Map"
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
		end
	end)
	Interact.onSearch(InventoryScreen.open)
	InventoryClient.onChanged(draw)
	Habits.onChanged(draw)
	Health.onChange(draw)
	InventoryClient.onRefused(function(_, why)
		if open then
			say(why)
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
		local made = layout
		if drag then
			drag.turned = not drag.turned
		elseif open and made then
			local tile = InventoryLayout.tileAt(made, mouse())
			send(tile and quick(tile))
		end
	end)
	Pointer.onBack(InventoryScreen.close)
	Pointer.onMoved(function(by)
		if open and layout then
			pan += by.X
			draw()
		end
	end)
	UserInputService.InputBegan:Connect(function(input)
		if not open then
			return
		end
		if input.KeyCode == Enum.KeyCode.R and drag then
			drag.turned = not drag.turned
		elseif layout then
			local key = QUICK[input.KeyCode]
			local tile = key and InventoryLayout.tileAt(layout, mouse())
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
		local x = mouse()
		for name, column in made.columns do
			if x >= column.x and x < column.x + column.w then
				local most = math.max(0, made.content[name] - column.h)
				scroll[name] = math.clamp(scroll[name] + pixels, 0, most)
				closeMenu()
				draw()
				return true
			end
		end
		return false
	end)
	RunService.RenderStepped:Connect(function(dt)
		if not open then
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
		local d = drag
		if #choices > 0 then
			local line = chosen(mouse())
			for i, row in choices do
				row.label.BackgroundColor3 = colour(if i == line then Look.bone else Look.panel)
				row.label.TextColor3 = colour(if i == line then Look.ink else Look.text)
			end
		end
		local _, now = Sheet.at(fixed, mouse())
		if now ~= over then
			over = now
			fixedView:draw(fixed, over)
		end
		-- To the edge with something, or with nothing but the mouse.
		if #choices == 0 and (if d then d.moving else Pointer.kind() == "mouse") then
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
				showDrag(d)
			end
		end
	end)
end

return InventoryScreen
