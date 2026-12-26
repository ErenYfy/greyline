--!strict
-- The gun building page of the lobby: shows the real gun in the world behind
-- the screen, turns it with the mouse and asks the server for each change.
-- Menu/GunsmithLayout decides what it looks like.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GunModel = require(ReplicatedStorage.Shared.GunModel)
local Guns = require(ReplicatedStorage.Shared.Guns)
local Gunsmith = require(ReplicatedStorage.Shared.Gunsmith)
local GunsmithLayout = require(ReplicatedStorage.Shared.Menu.GunsmithLayout)
local Inventory = require(ReplicatedStorage.Shared.Inventory)
local InventoryClient = require("./InventoryClient")
local InventoryScreen = require("./InventoryScreen")
local Items = require(ReplicatedStorage.Shared.Items)
local Look = require(ReplicatedStorage.Shared.Menu.Look)
local Models = require("./Models")
local Money = require(ReplicatedStorage.Shared.Economy.Money)
local Pieces = require(ReplicatedStorage.Shared.Gunsmith.Pieces)
local Pointer = require("./Pointer")
local Sheet = require(ReplicatedStorage.Shared.Menu.Sheet)

local GunsmithScreen = {}

local STAGE = CFrame.new(0, 4000, 0) -- far from everything else
local START: GunsmithLayout.Turned = { yaw = 14, pitch = -6, near = 1 }
local TURN = 0.35 -- degrees per pixel
local NOTICE = 3 -- seconds

local open = false
local gunUid: string? = nil
local place: GunsmithLayout.Place? = nil
local hover: string? = nil
local all = false
local scroll, most = 0, 0
local look = table.clone(START)
local notice: string? = nil
local noticeUntil = 0

local grabbed: Vector2? = nil
local model: GunModel.GunModel? = nil
local shown = "" -- which gun with which parts the model is
local stage: Folder? = nil
local fieldBefore = 70

-- What there is to build with, worked out again when something changes.
local guns: { Items.Item } = {}
local owned: { [string]: number } = {}
local where: { [string]: { root: string, uid: string } } = {}
local sheet: Sheet.Sheet = {}
local drawn = ""
local version = 0

local function say(text: string)
	notice, noticeUntil = text, os.clock() + NOTICE
end

local function stash(): Items.Item?
	for _, root in InventoryClient.roots() do
		if string.sub(root.id, 1, 6) == "@stash" then
			return root
		end
	end
	return nil
end

local function rootOf(uid: string): string?
	for _, root in InventoryClient.roots() do
		if Inventory.contains(root, uid) then
			return root.uid
		end
	end
	return nil
end

local function gather()
	version += 1
	guns, owned, where = {}, {}, {}
	local roots: { Items.Item } = {}
	for _, root in { InventoryClient.person() or false, stash() or false } :: { any } do
		if root then
			table.insert(roots, root)
		end
	end
	for _, root in roots do
		Inventory.walk(root, function(item)
			local def = Items.get(item.id)
			if def and def.gun and Gunsmith.moddable(item.id) then
				table.insert(guns, item)
			end
			for _, grid in item.grids or {} do
				for _, placed in grid do
					local loose = Items.get(placed.item.id)
					if loose and loose.part then
						owned[loose.part] = (owned[loose.part] or 0) + 1
						-- The stash comes last, so its parts are used first.
						where[loose.part] = { root = root.uid, uid = placed.item.uid }
					end
				end
			end
			return false
		end)
	end
end

local function current(): (Items.Item?, number)
	for i, gun in guns do
		if gun.uid == gunUid then
			return gun, i
		end
	end
	return guns[1], 1
end

local function build(): Folder
	local folder = Instance.new("Folder")
	folder.Name = "GunBuilding"
	local wall = Instance.new("Part")
	wall.Name = "Wall"
	wall.Anchored, wall.CanCollide, wall.CanQuery, wall.CanTouch = true, false, false, false
	wall.Size = Vector3.new(120, 80, 1)
	wall.Material = Enum.Material.SmoothPlastic
	wall.Color = Color3.fromRGB(Look.line[1], Look.line[2], Look.line[3])
	wall.CastShadow = false
	wall.Parent = folder
	-- One light over the camera's shoulder, a softer one from the other side.
	for _, light in
		{
			{ name = "Key", bright = 7, colour = Color3.fromRGB(255, 240, 216) },
			{ name = "Fill", bright = 4, colour = Color3.fromRGB(255, 226, 186) },
		}
	do
		local holder = Instance.new("Part")
		holder.Name = light.name
		holder.Anchored, holder.CanCollide, holder.CanQuery, holder.CanTouch = true, false, false, false
		holder.Transparency = 1
		holder.Size = Vector3.one
		local lamp = Instance.new("PointLight")
		lamp.Brightness, lamp.Color, lamp.Range, lamp.Shadows = light.bright, light.colour, 26, false
		lamp.Parent = holder
		holder.Parent = folder
	end
	folder.Parent = workspace
	return folder
end

local function show(gun: Items.Item, view: CFrame, field: number)
	local def = Guns.get(gun.id)
	if def == nil then
		return
	end
	local ids = { gun.uid }
	for _, part in Gunsmith.layout(gun).parts do
		table.insert(ids, part.id)
	end
	local now = table.concat(ids, " ")
	local folder = stage or build()
	stage = folder
	if now ~= shown then
		shown = now
		if model then
			model:destroy()
			model = nil
		end
		local names = Pieces.needs(gun.id, gun)
		local here = Models.here(names)
		if not here then
			Models.with(names, function()
				if shown == now then
					shown, drawn = "", "" -- drawn on the next frame
				end
			end)
		end
		local pivot = def.rig.pivots.Magazine
		local made = if here then GunModel.new(gun.id, pivot, gun) else nil
		model = made
		if made then
			made.root.Parent = folder
			-- A gun without its magazine is shown without one.
			local fitted = gun.parts and gun.parts.magazine
			made:pose(STAGE, {}, if fitted then STAGE * CFrame.new(pivot) else nil)
		end
	end
	local from = STAGE * view
	local camera = workspace.CurrentCamera
	camera.CameraType = Enum.CameraType.Scriptable
	camera.CFrame = from
	camera.FieldOfView = field
	local spots: { [string]: CFrame } = {
		Wall = from * CFrame.new(0, 0, -view.Position.Magnitude - 14),
		Key = from * CFrame.new(-5, 7, -2),
		Fill = from * CFrame.new(8, 1, -4),
	}
	for name, frame in spots do
		local part = folder:FindFirstChild(name)
		if part and part:IsA("BasePart") then
			part.CFrame = frame
		end
	end
end

-- Returns why not, or nil when it opened.
function GunsmithScreen.open(): string?
	gather()
	if #guns == 0 then
		return "You have no gun to build on"
	end
	open = true
	place, hover, scroll, look = nil, nil, 0, table.clone(START)
	fieldBefore = workspace.CurrentCamera.FieldOfView
	return nil
end

function GunsmithScreen.close()
	if not open then
		return
	end
	open = false
	grabbed = nil
	shown, drawn = "", ""
	if model then
		model:destroy()
		model = nil
	end
	if stage then
		stage:Destroy()
		stage = nil
	end
	workspace.CurrentCamera.CameraType = Enum.CameraType.Custom
	workspace.CurrentCamera.FieldOfView = fieldBefore
end

local function turn(by: Vector2)
	look.yaw -= by.X * TURN
	look.pitch = math.clamp(look.pitch - by.Y * TURN, -80, 80)
end

-- A swipe or the right stick. They tell how the page moves, the gun goes along.
function GunsmithScreen.turn(by: Vector2)
	turn(-by)
end

-- The mouse went down on nothing: it turns the gun until it's let go.
function GunsmithScreen.grab()
	grabbed = Pointer.at()
end

function GunsmithScreen.solve(width: number, height: number, notes: { [string]: string }): Sheet.Sheet?
	local gun, index = current()
	if not open or gun == nil then
		return nil
	end
	local mouse = Pointer.at()
	if grabbed then
		turn(mouse - grabbed)
		grabbed = mouse
	end
	local under = Sheet.at(sheet, mouse.X, mouse.Y)
	hover = if under and under.name == "part" and grabbed == nil then under.arg else nil
	local says = if os.clock() < noticeUntil then notice else nil
	-- Working everything out takes a moment, so only when something changed.
	local key = table.concat(
		{
			version,
			width,
			height,
			gun.uid,
			if place then place.holder .. place.slot else "",
			hover or "",
			tostring(all),
			scroll,
			look.yaw,
			look.pitch,
			look.near,
			says or "",
			notes.quests or "",
			notes.hideout or "",
			notes.insurance or "",
		} :: { any },
		"|"
	)
	if key ~= drawn then
		drawn = key
		local home = stash()
		local out = GunsmithLayout.solve({
			width = width,
			height = height,
			gun = gun,
			owned = owned,
			place = place,
			hover = hover,
			all = all,
			scroll = scroll,
			look = look,
			notice = says,
			guns = #guns,
			index = index,
			money = home and Money.has(home),
			notes = notes,
		})
		sheet, most = out.sheet, out.most
		show(gun, out.camera, out.field)
	end
	return sheet
end

local function change(part: string?)
	local gun, at = current(), place
	local to = gun and rootOf(gun.uid)
	if gun == nil or at == nil or to == nil then
		return
	end
	if part == nil then
		local problem = Gunsmith.check(gun, at.holder, at.slot)
		local home = stash() or InventoryClient.person()
		if problem then
			say(InventoryScreen.why(problem))
		elseif home then
			InventoryClient.ask("fit", home.uid, nil, to, at.holder, at.slot)
		end
		return
	end
	local mine = where[part]
	if mine == nil then
		say("You don't have that part")
		return
	end
	local problem = Gunsmith.check(gun, at.holder, at.slot, Inventory.new(part, mine.uid))
	if problem then
		say(InventoryScreen.why(problem))
	else
		InventoryClient.ask("fit", mine.root, mine.uid, to, at.holder, at.slot)
	end
end

-- False when the click leaves this page.
function GunsmithScreen.click(action: Sheet.Action): boolean
	if action.name == "back" then
		return false
	elseif action.name == "place" then
		place, scroll = action.arg, 0
	elseif action.name == "all" then
		all, scroll = action.arg, 0
	elseif action.name == "next" then
		local _, index = current()
		gunUid = guns[index % #guns + 1].uid
		place, scroll, look = nil, 0, table.clone(START)
	elseif action.name == "part" then
		change(action.arg)
	elseif action.name == "off" then
		change(nil)
	end
	return true
end

function GunsmithScreen.start()
	InventoryClient.onChanged(function()
		if open then
			-- The same gun stays in view, whatever moved.
			local gun = current()
			gunUid = gun and gun.uid
			gather()
		end
	end)
	InventoryClient.onRefused(function(name, why)
		if open and name == "fit" then
			say(InventoryScreen.why(why))
		end
	end)
	Pointer.onReleased(function()
		grabbed = nil
	end)
	Pointer.onScrolled(function(pixels)
		if not open then
			return false
		end
		if GunsmithLayout.inList(workspace.CurrentCamera.ViewportSize, Pointer.at()) then
			scroll = math.clamp(scroll + pixels, 0, most)
			return true
		elseif Pointer.kind() == "mouse" then
			look.near = math.clamp(look.near * 1.12 ^ (-pixels / 90), 0.7, 4)
		end
		return false
	end)
end

return GunsmithScreen
