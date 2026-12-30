--!strict
-- The gun building page of the lobby: shows the real gun in the world behind
-- the screen, turns it with the mouse and asks the server for each change.
-- Menu/GunsmithLayout decides what it looks like.
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Air = require("./Air")
local Builder = require(ReplicatedStorage.Shared.Map.Builder)
local Ease = require(ReplicatedStorage.Shared.Core.Ease)
local GunModel = require(ReplicatedStorage.Shared.GunModel)
local Guns = require(ReplicatedStorage.Shared.Guns)
local Gunsmith = require(ReplicatedStorage.Shared.Gunsmith)
local GunsmithLayout = require(ReplicatedStorage.Shared.Menu.GunsmithLayout)
local Inventory = require(ReplicatedStorage.Shared.Inventory)
local InventoryClient = require("./InventoryClient")
local InventoryScreen = require("./InventoryScreen")
local Items = require(ReplicatedStorage.Shared.Items)
local Models = require("./Models")
local Money = require(ReplicatedStorage.Shared.Economy.Money)
local Pieces = require(ReplicatedStorage.Shared.Gunsmith.Pieces)
local Pointer = require("./Pointer")
local ProgressClient = require("./ProgressClient")
local Quests = require(ReplicatedStorage.Shared.Progress.Quests)
local Set = require(ReplicatedStorage.Shared.Menu.Set)
local Sheet = require(ReplicatedStorage.Shared.Menu.Sheet)

local GunsmithScreen = {}

local STAGE = CFrame.new(0, 4000, 0) -- far from everything else
local START: GunsmithLayout.Turned = { yaw = 8, pitch = -5, near = 1 }
local TURN = 0.35 -- degrees per pixel
local NOTICE = 3 -- seconds
local SLIDE = 0.28 -- seconds the list takes to come in
local STILL = 5 -- pixels a click may move

local open = false
local gunUid: string? = nil
local place: GunsmithLayout.Place? = nil
local listed: GunsmithLayout.Place? = nil -- the last one, while its list slides out
local adding = false -- the places with nothing on them are shown
local listing = false -- the list on the right is about those, also while it slides out
local over: GunsmithLayout.Place? = nil -- under the mouse
local side, sideAt = 0, 0 -- how far the list is in, and when that was
local pressedAt: Vector2? = nil -- on nothing, to turn the gun or to close the list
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
local blur: DepthOfFieldEffect? = nil -- of what is behind the gun
local air = Air.new(Set.AIR)
local fieldBefore = 70

-- What there is to build with, worked out again when something changes.
local guns: { Items.Item } = {}
local owned: { [string]: number } = {}
local where: { [string]: { root: string, uid: string } } = {}
local fits: { [string]: number } = {} -- parts for each free place
local fitsFor = "" -- which gun and parts that was counted with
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

-- The bench behind the gun, as soon as its models are here.
local function furnish(folder: Folder)
	local sketch = Set.workshop()
	Models.with(Builder.needs({ sketch }), function()
		if stage ~= folder then
			return
		end
		local room = Builder.build("Workshop", sketch)
		for _, thing in room:GetDescendants() do
			if thing:IsA("BasePart") then
				thing.CanCollide, thing.CanQuery, thing.CanTouch = false, false, false
				thing.CFrame = STAGE * thing.CFrame
			elseif thing:IsA("Light") then
				thing.Shadows = false
			end
		end
		room.Parent = folder
	end)
end

-- The eye stays where it is and the gun is turned, so the room stands still.
local function build(): Folder
	local folder = Instance.new("Folder")
	folder.Name = "GunBuilding"
	for _, light in Set.GUN_LAMPS do
		local holder = Instance.new("Part")
		holder.Name = "Lamp"
		holder.Anchored, holder.CanCollide, holder.CanQuery, holder.CanTouch = true, false, false, false
		holder.Transparency = 1
		holder.Size = Vector3.one
		holder.CFrame = STAGE * CFrame.new(light.at[1], light.at[2], light.at[3])
		local lamp = Instance.new("PointLight")
		lamp.Brightness, lamp.Range, lamp.Shadows = light.bright, light.range, false
		lamp.Color = Color3.fromRGB(light.colour[1], light.colour[2], light.colour[3])
		lamp.Parent = holder
		holder.Parent = folder
	end
	local far = Instance.new("DepthOfFieldEffect")
	far.Name = "Workshop"
	far.FocusDistance, far.InFocusRadius, far.NearIntensity, far.FarIntensity = 6, 6, 0, 0.6
	far.Parent = Lighting
	blur = far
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
	if stage == nil then
		stage = folder
		furnish(folder)
	end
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
		local made = if here then GunModel.new(gun.id, def.rig.pivots.Magazine, gun) else nil
		model = made
		if made then
			made.root.Parent = folder
		end
	end
	local made = model
	if made then
		local pivot, turned = def.rig.pivots.Magazine, STAGE * view:Inverse()
		-- A gun without its magazine is shown without one.
		local fitted = gun.parts and gun.parts.magazine
		made:pose(turned, {}, if fitted then turned * CFrame.new(pivot) else nil)
	end
	local camera = workspace.CurrentCamera
	camera.CameraType = Enum.CameraType.Scriptable
	camera.CFrame = STAGE
	camera.FieldOfView = field
end

-- Returns why not, or nil when it opened. With `uid` on that gun.
function GunsmithScreen.open(uid: string?): string?
	gather()
	gunUid = uid or gunUid
	if #guns == 0 then
		return "You have no gun to build on"
	end
	open = true
	place, hover, scroll, look = nil, nil, 0, table.clone(START)
	listed, side, adding, listing, over = nil, 0, false, false, nil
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
	if blur then
		blur:Destroy()
		blur = nil
	end
	air:away()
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
	pressedAt = grabbed
end

function GunsmithScreen.solve(width: number, height: number, notes: { [string]: string }): Sheet.Sheet?
	local gun, index = current()
	if not open or gun == nil then
		return nil
	end
	air:put()
	local mouse = Pointer.at()
	if grabbed then
		turn(mouse - grabbed)
		grabbed = mouse
	end
	local under = Sheet.at(sheet, mouse.X, mouse.Y)
	hover = if under and under.name == "part" and grabbed == nil then under.arg else nil
	over = if under and under.name == "place" and grabbed == nil then under.arg else nil
	if place or adding then
		listed, listing = place, adding
	end
	local now = os.clock()
	local step = math.min(now - sideAt, 0.1) / SLIDE
	side = math.clamp(side + (if place or adding then step else -step), 0, 1)
	sideAt = now
	local says = if os.clock() < noticeUntil then notice else nil
	local orders: { GunsmithLayout.Order }, taken = {}, {}
	local progress = ProgressClient.get()
	for _, quest in if progress then Quests.running(progress) else {} do
		for _, task in quest.tasks do
			if task.kind == "build" then
				table.insert(orders, { task = task, name = quest.name })
				table.insert(taken, quest.id)
			end
		end
	end
	-- Working everything out takes a moment, so only when something changed.
	local key = table.concat(
		{
			version,
			width,
			height,
			gun.uid,
			if place then place.holder .. place.slot else "",
			side,
			if over then over.holder .. over.slot else "",
			tostring(adding),
			hover or "",
			tostring(all),
			scroll,
			look.yaw,
			look.pitch,
			look.near,
			says or "",
			notes.quests or "",
			table.concat(taken, " "),
			notes.hideout or "",
			notes.insurance or "",
		} :: { any },
		"|"
	)
	if key ~= drawn then
		drawn = key
		if adding and fitsFor ~= `{version} {gun.uid}` then
			fitsFor = `{version} {gun.uid}`
			fits = GunsmithLayout.fits(gun, owned)
		end
		local home = stash()
		local out = GunsmithLayout.solve({
			width = width,
			height = height,
			gun = gun,
			owned = owned,
			place = listed,
			side = Ease.smooth(side),
			fits = fits,
			adding = listing and side > 0,
			over = over,
			hover = hover,
			all = all,
			scroll = scroll,
			look = look,
			notice = says,
			guns = #guns,
			index = index,
			money = home and Money.has(home),
			notes = notes,
			orders = orders,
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

-- From a place to the free ones if it came from there, then the list goes, then the page.
function GunsmithScreen.back(): boolean
	local was = place ~= nil or adding
	if place and adding then
		place = nil
	else
		place, adding = nil, false
	end
	return was
end

-- False when the click leaves this page.
function GunsmithScreen.click(action: Sheet.Action): boolean
	if action.name == "back" then
		return false
	elseif action.name == "place" then
		local to = action.arg
		local same = place and place.holder == to.holder and place.slot == to.slot
		place, scroll = if same then nil else to, 0
	elseif action.name == "add" then
		-- From a place back to all of them, and from those out again.
		adding = place ~= nil or not adding
		place, scroll = nil, 0
	elseif action.name == "all" then
		all, scroll = action.arg, 0
	elseif action.name == "next" then
		local _, index = current()
		gunUid = guns[index % #guns + 1].uid
		place, listed, side, scroll, look = nil, nil, 0, 0, table.clone(START)
		adding, listing = false, false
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
		local from = pressedAt
		grabbed, pressedAt = nil, nil
		if open and from and (Pointer.at() - from).Magnitude < STILL then
			place, adding = nil, false -- a click beside everything
		end
	end)
	Pointer.onScrolled(function(pixels)
		if not open then
			return false
		end
		if place and GunsmithLayout.inList(workspace.CurrentCamera.ViewportSize, Pointer.at()) then
			scroll = math.clamp(scroll + pixels, 0, most)
			return true
		elseif Pointer.kind() == "mouse" then
			look.near = math.clamp(look.near * 1.12 ^ (-pixels / 90), 0.7, 4)
		end
		return false
	end)
end

return GunsmithScreen
