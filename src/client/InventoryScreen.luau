--!strict
-- The inventory screen. Shared/Menu/InventoryLayout decides where everything
-- goes and InventoryMoves what an action means; this file only draws boxes and
-- listens to the mouse.
--
-- Drag to move · R turns · Shift-drag takes half · Ctrl-click moves quickly ·
-- right click for more · 4 to 9 put what is under the mouse on that key.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Body = require(ReplicatedStorage.Shared.Health.Body)
local Habits = require("./Habits")
local Health = require("./Health")
local Input = require("./Input")
local Interact = require("./Interact")
local Inventory = require(ReplicatedStorage.Shared.Inventory)
local InventoryClient = require("./InventoryClient")
local InventoryLayout = require(ReplicatedStorage.Shared.Menu.InventoryLayout)
local InventoryMoves = require(ReplicatedStorage.Shared.Menu.InventoryMoves)
local InventorySheet = require(ReplicatedStorage.Shared.Menu.InventorySheet)
local Items = require(ReplicatedStorage.Shared.Items)
local LootRoll = require(ReplicatedStorage.Shared.Inventory.LootRoll)
local Mirror = require("./Mirror")
local Pictures = require(ReplicatedStorage.Shared.Items.Pictures)
local Quick = require(ReplicatedStorage.Shared.Inventory.Quick)
local Sheet = require(ReplicatedStorage.Shared.Menu.Sheet)
local SheetView = require("./SheetView")
local Stamina = require(ReplicatedStorage.Shared.Stamina)
local Style = require(ReplicatedStorage.Shared.Menu.Style)
local Widgets = require(ReplicatedStorage.Shared.Menu.Widgets)

type Drag = {
	root: string,
	item: Items.Item,
	turned: boolean,
	half: boolean,
	startX: number,
	startY: number,
	moving: boolean,
}

local InventoryScreen = {}

local FONT = Font.new(Style.font, Enum.FontWeight.SemiBold)
local START_DRAG = 5 -- pixels before a press becomes a drag
local LOOK_AGAIN = 0.4 -- seconds between checks for things nearby
local SCROLL_STEP = 90

local QUICK: { [EnumItem]: string } = {
	[Enum.KeyCode.Four] = "4",
	[Enum.KeyCode.Five] = "5",
	[Enum.KeyCode.Six] = "6",
	[Enum.KeyCode.Seven] = "7",
	[Enum.KeyCode.Eight] = "8",
	[Enum.KeyCode.Nine] = "9",
}

local gui: ScreenGui
local fixedView: SheetView.SheetView
local fixed: Sheet.Sheet = {}
local over: number? = nil -- what the mouse is on, of the fixed things
local parts: { [InventoryLayout.Column]: { frame: Frame, view: SheetView.SheetView } } = {} :: any
local mirror: Mirror.Mirror
local dressed = "" -- what the soldier in the picture wears
local tabs: { Widgets.Tab } = { { text = "GEAR" } }
local active = 1
local goTo: ((page: string) -> ())? = nil
local filter: LootRoll.Sort? = nil
local hover: Frame
local ghost: Frame
local menu: Frame
local notice: TextLabel
local layout: InventoryLayout.Layout? = nil
local scroll: { [InventoryLayout.Column]: number } = { worn = 0, carried = 0, other = 0 }
local drag: Drag? = nil
local looking: { string } = {}
local lookedAt = 0
local noticeUntil = 0
local open = false

local WHY: { [string]: string } = {
	space = "No room there",
	clash = "Something you wear is in the way",
	slot = "Doesn't go there",
	inside = "A bag can't go inside itself",
	armor = "Doesn't fit over the armor you're wearing",
	caliber = "Wrong caliber",
	full = "Already full",
	gone = "It's gone",
	class = "Too big for this gun",
	covered = "Another part covers that place",
	blocked = "Another part is in the way",
	needs = "Needs another part first",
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
local function money(): string?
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
	return if total then Sheet.number(total) else nil
end

local function meters(person: Items.Item): { InventorySheet.Meter }
	local list: { InventorySheet.Meter } = {}
	local body = Health.body()
	if body then
		local hp, most = Body.total(body)
		local function add(name: string, value: number, of: number, c: Style.Colour)
			table.insert(
				list,
				{ name = name, value = tostring(math.ceil(value)), share = value / of, colour = c }
			)
		end
		add("HEALTH", hp, most, Style.health)
		add("WATER", body.water, 100, Style.water)
		add("ENERGY", body.energy, 100, Style.energy)
	end
	local weight = Inventory.weight(person)
	table.insert(list, {
		name = "WEIGHT",
		value = string.format("%.1f kg", weight),
		share = weight / Stamina.FULL,
		colour = if weight > Stamina.LIGHT then Style.accent else Style.weight,
	})
	return list
end

local function wornNow(person: Items.Item): string
	local ids = {}
	local worn: { [string]: Items.Item } = person.parts or {}
	for slot, item in worn do
		table.insert(ids, `{slot} {item.uid}`)
	end
	table.sort(ids)
	return table.concat(ids, ",")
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
	local around = others()
	local made = InventoryLayout.solve({
		width = size.X,
		height = size.Y,
		person = person,
		others = around,
		scroll = scroll,
		hidden = Habits.hidden,
		keyOf = Habits.keyOf,
	})
	layout = made
	local cash = money()
	local sheets = InventorySheet.build(made, {
		width = size.X,
		height = size.Y,
		tabs = tabs,
		active = active,
		money = cash,
		meters = meters(person),
		filter = if cash then filter else nil,
		filters = cash ~= nil,
		dragging = if drag and drag.moving then drag.item.uid else nil,
		scroll = scroll,
	})
	fixed = sheets.fixed
	fixedView:draw(fixed, over)
	for name, column in made.columns do
		local part = parts[name]
		part.frame.Position = UDim2.fromOffset(column.x, column.y)
		part.frame.Size = UDim2.fromOffset(column.w, column.h)
		part.view:draw(sheets.columns[name])
	end
	mirror.frame.Position = UDim2.fromOffset(made.soldier.x, made.soldier.y)
	mirror.frame.Size = UDim2.fromOffset(made.soldier.w, made.soldier.h)
	local now = wornNow(person)
	if now ~= dressed then
		dressed = now
		mirror:refresh()
	end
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
	elseif ask.name == "use" then
		Health.use(ask.args[1])
		InventoryScreen.close() -- it takes both hands and your eyes
	else
		InventoryClient.ask(ask.name, table.unpack(ask.args, 1, 5))
	end
end

local function mouse(): (number, number)
	local at = UserInputService:GetMouseLocation()
	return at.X, at.Y
end

local function count(d: Drag): number?
	local all = Inventory.count(d.item)
	return if d.half and all > 1 then all // 2 else nil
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
	local ask, drop = plan(d)
	hover.Visible = ask ~= nil and drop ~= nil
	if ask and drop then
		hover.BackgroundColor3 = colour(if ask.problem then Style.bad else Style.good)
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
	drag = nil
	ghost.Visible = false
	hover.Visible = false
end

local function closeMenu()
	menu.Visible = false
	menu:ClearAllChildren()
end

local function openMenu(tile: InventoryLayout.Tile, x: number, y: number)
	closeMenu()
	local person = InventoryClient.person()
	if person == nil then
		return
	end
	local list =
		InventoryMoves.choices(InventoryClient.roots(), person.uid, tile.root, tile.item, tile.hidden)
	for i, choice in list do
		local button = Instance.new("TextButton")
		button.Position = UDim2.fromOffset(0, (i - 1) * 30)
		button.Size = UDim2.new(1, 0, 0, 30)
		button.BackgroundColor3 = colour(Style.panel)
		button.BorderSizePixel = 0
		button.FontFace = FONT
		button.TextSize = math.floor(14 * Style.fontScale)
		button.TextColor3 = colour(Style.text)
		button.TextXAlignment = Enum.TextXAlignment.Left
		button.Text = `   {choice.label}`
		button.Parent = menu
		button.Activated:Connect(function()
			closeMenu()
			send(choice.ask)
		end)
	end
	menu.Size = UDim2.fromOffset(210, #list * 30)
	menu.Position = UDim2.fromOffset(
		math.min(x, gui.AbsoluteSize.X - 214),
		math.min(y, gui.AbsoluteSize.Y - #list * 30 - 4)
	)
	menu.Visible = #list > 0
end

local function inMenu(x: number, y: number): boolean
	local at, size = menu.AbsolutePosition, menu.AbsoluteSize
	-- The gui ignores the top bar, the reported position doesn't.
	local top = at.Y - gui.AbsolutePosition.Y
	return menu.Visible and x >= at.X and x < at.X + size.X and y >= top and y < top + size.Y
end

local function press(kind: Enum.UserInputType)
	local made, person = layout, InventoryClient.person()
	if made == nil or person == nil then
		return
	end
	local x, y = mouse()
	if inMenu(x, y) then
		return
	end
	closeMenu()
	local action = Sheet.at(fixed, x, y)
	if action and kind == Enum.UserInputType.MouseButton1 then
		if action.name == "filter" then
			filter = action.arg
			draw()
		elseif action.name == "tab" and goTo then
			InventoryScreen.close()
			goTo(action.arg)
		end
		return
	end
	local tile = InventoryLayout.tileAt(made, x, y)
	if tile == nil then
		return
	end
	if kind == Enum.UserInputType.MouseButton2 then
		openMenu(tile, x, y)
	elseif UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) then
		local first = others()[1]
		local other = first and first.uid
		send(InventoryMoves.quick(InventoryClient.roots(), person.uid, tile.root, tile.item, other))
	else
		drag = {
			root = tile.root,
			item = tile.item,
			turned = tile.turned,
			half = UserInputService:IsKeyDown(Enum.KeyCode.LeftShift),
			startX = x,
			startY = y,
			moving = false,
		}
	end
end

local function release()
	local d = drag
	if d and d.moving then
		local ask = plan(d)
		local x = mouse()
		stopDrag()
		if ask then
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
		if type(uid) == "string" and #now < 6 then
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
	if open or InventoryClient.person() == nil then
		return
	end
	open = true
	gui.Enabled = true
	UserInputService.MouseIconEnabled = true
	Input.setMenu(true)
	scroll.worn, scroll.carried, scroll.other = 0, 0, 0
	filter, dressed = nil, ""
	lookedAt = os.clock()
	lookAround()
	draw()
end

function InventoryScreen.close()
	if not open then
		return
	end
	open = false
	gui.Enabled = false
	UserInputService.MouseIconEnabled = false
	Input.setMenu(false)
	stopDrag()
	closeMenu()
	over = nil
	fixedView:draw(fixed) -- the mouse is on nothing any more
	InventoryClient.ask("stop")
	for _, uid in looking do
		InventoryClient.leave(uid)
	end
	looking = {}
end

local function build()
	gui = Instance.new("ScreenGui")
	gui.Name = "Inventory"
	gui.IgnoreGuiInset = true
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 10
	gui.Enabled = false
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	-- A first-person camera holds the mouse unless a modal button is showing.
	local back = Instance.new("TextButton")
	back.Modal = true
	back.Text = ""
	back.AutoButtonColor = false
	back.Size = UDim2.fromScale(1, 1)
	back.BackgroundColor3 = colour(Style.back)
	back.BackgroundTransparency = Style.backFade
	back.BorderSizePixel = 0
	back.Parent = gui
	mirror = Mirror.new(gui)
	for _, name in { "worn", "carried", "other" } :: { InventoryLayout.Column } do
		local frame = box(gui, 0, 0, 0, 0, Style.back)
		frame.BackgroundTransparency = 1
		frame.ClipsDescendants = true
		frame.ZIndex = 2
		parts[name] = { frame = frame, view = SheetView.new(frame) }
	end
	local front = box(gui, 0, 0, 0, 0, Style.back)
	front.Size = UDim2.fromScale(1, 1)
	front.BackgroundTransparency = 1
	front.ZIndex = 3
	fixedView = SheetView.new(front)
	hover = box(gui, 0, 0, 0, 0, Style.good)
	hover.BackgroundTransparency = 0.6
	hover.ZIndex = 4
	hover.Visible = false
	ghost = box(gui, 0, 0, 0, 0, Style.accent)
	ghost.BackgroundTransparency = 0.5
	ghost.ZIndex = 5
	ghost.Visible = false
	menu = box(gui, 0, 0, 0, 0, Style.panel)
	menu.Visible = false
	menu.ZIndex = 6
	notice = Instance.new("TextLabel")
	notice.BackgroundTransparency = 1
	notice.FontFace = FONT
	notice.TextSize = math.floor(16 * Style.fontScale)
	notice.TextColor3 = colour(Style.bad)
	notice.TextYAlignment = Enum.TextYAlignment.Bottom
	notice.Size = UDim2.new(1, 0, 1, -72) -- above the strip at the foot
	notice.ZIndex = 7
	notice.Parent = gui
end

-- The lobby shows the names of its pages at the top; `go` opens one.
function InventoryScreen.pages(list: { Widgets.Tab }, here: number, go: (page: string) -> ())
	tabs, active, goTo = list, here, go
end

function InventoryScreen.start()
	build()
	Input.onPressed("inventory", function()
		if open then
			InventoryScreen.close()
		else
			InventoryScreen.open()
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
	UserInputService.InputBegan:Connect(function(input)
		if not open then
			return
		end
		if
			input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.MouseButton2
		then
			press(input.UserInputType)
		elseif input.KeyCode == Enum.KeyCode.R and drag then
			drag.turned = not drag.turned
		elseif layout then
			local key = QUICK[input.KeyCode]
			local tile = key and InventoryLayout.tileAt(layout, mouse())
			if key and tile and not tile.hidden and Quick.can(tile.item.id) then
				Habits.setKey(key, tile.item.id)
			end
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if open and input.UserInputType == Enum.UserInputType.MouseButton1 then
			release()
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		local made = layout
		if not open or made == nil or input.UserInputType ~= Enum.UserInputType.MouseWheel then
			return
		end
		local x = mouse()
		for name, column in made.columns do
			if x >= column.x and x < column.x + column.w then
				local most = math.max(0, made.content[name] - column.h)
				scroll[name] = math.clamp(scroll[name] - input.Position.Z * SCROLL_STEP, 0, most)
				closeMenu()
				draw()
			end
		end
	end)
	RunService.RenderStepped:Connect(function()
		if not open then
			return
		end
		notice.Visible = os.clock() < noticeUntil
		if os.clock() - lookedAt > LOOK_AGAIN then
			lookedAt = os.clock()
			lookAround()
		end
		local d = drag
		local _, now = Sheet.at(fixed, mouse())
		if now ~= over then
			over = now
			fixedView:draw(fixed, over)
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
