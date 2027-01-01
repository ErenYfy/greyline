--!strict
-- The gun building page of the lobby: shows the real gun in the world behind
-- the screen, turns it with the mouse and asks the server for each change.
-- Menu/GunsmithLayout decides what it looks like.
local Lighting = game:GetService("Lighting")
local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Air = require("./Air")
local Builder = require(ReplicatedStorage.Shared.Map.Builder)
local Builds = require(ReplicatedStorage.Shared.Gunsmith.Builds)
local Figure = require("./Figure")
local GunModel = require(ReplicatedStorage.Shared.GunModel)
local Guns = require(ReplicatedStorage.Shared.Guns)
local Gunsmith = require(ReplicatedStorage.Shared.Gunsmith)
local GunsmithLayout = require(ReplicatedStorage.Shared.Menu.GunsmithLayout)
local Inventory = require(ReplicatedStorage.Shared.Inventory)
local InventoryClient = require("./InventoryClient")
local InventoryScreen = require("./InventoryScreen")
local Items = require(ReplicatedStorage.Shared.Items)
local MenuPlace = require("./MenuPlace")
local Models = require("./Models")
local Money = require(ReplicatedStorage.Shared.Economy.Money)
local Net = require(ReplicatedStorage.Shared.Net)
local PartShop = require(ReplicatedStorage.Shared.Traders.PartShop)
local Pieces = require(ReplicatedStorage.Shared.Gunsmith.Pieces)
local Pointer = require("./Pointer")
local ProgressClient = require("./ProgressClient")
local Quests = require(ReplicatedStorage.Shared.Progress.Quests)
local Set = require(ReplicatedStorage.Shared.Menu.Set)
local Sheet = require(ReplicatedStorage.Shared.Menu.Sheet)
local TraderLayout = require(ReplicatedStorage.Shared.Traders.TraderLayout)
local TraderScreen = require("./TraderScreen")

local GunsmithScreen = {}

-- Under the place of the main menu (client/MenuPlace), and there before the page is
-- opened: lamps need seconds before they shine on what is new or was far away.
local UNDER = CFrame.new(0, -24, 10) -- your place in the menu, near enough for the lamps
local STAGE = Set.PLACE * UNDER
local START: GunsmithLayout.Turned = { yaw = 8, pitch = -5, near = 1 }
local TURN = 0.35 -- degrees per pixel
local NOTICE = 3 -- seconds
local WAIT = 4 -- seconds until what was bought has to be here
local CLEAR, PATIENCE = 0.97, 2 -- a gun without its pictures: how clear, and seconds at most
local STILL = 5 -- pixels a click may move

local open = false
local gunUid: string? = nil
local place: GunsmithLayout.Place? = nil
local over: GunsmithLayout.Place? = nil -- under the mouse
local overGun: string? = nil
local pressedAt: Vector2? = nil -- on nothing, to turn the gun or to leave the place
local hover: GunsmithLayout.Loose? = nil
local all = true -- parts you don't have too: most can be bought right there
local scroll, most = 0, 0
local gunScroll, mostGuns = 0, 0
local look = table.clone(START)
local notice: string? = nil
local noticeUntil = 0

local grabbed: Vector2? = nil
local model: GunModel.GunModel? = nil
local fresh = false -- nothing was changed on it since the page opened
local shown = "" -- which gun with which parts the model is
local stage: Folder? = nil
local blur: DepthOfFieldEffect? = nil -- of what is behind the gun
local air = Air.new(Set.AIR)
local fieldBefore = 70

-- What there is to build with, worked out again when something changes.
local guns: { { item: Items.Item, worn: boolean } } = {}
local owned: { [string]: number } = {}
local where: { [string]: { root: string, uid: string } } = {}
local loose: { GunsmithLayout.Loose } = {} -- parts that fit the gun
local fits: { [string]: number } = {} -- how many of them go on each free place
local looseFor = "" -- which gun and parts that was worked out with
local shop: { [string]: PartShop.Sold } = {}
local sure: string? = nil -- the part that was clicked once to buy it
local coming: { new: GunsmithLayout.Loose, gun: string, till: number }? = nil -- bought, goes on when it's here
local builds: { Builds.Build } = {} -- all that are saved
local saved: { GunsmithLayout.Saved } = {} -- those of this gun
local savedFor = ""
local side: ("yours" | "buy" | "builds")? = nil -- what the right shows while no place is chosen
local offers: { GunsmithLayout.Loose } = {} -- what traders have for the gun
local offersFor = ""
local sureBuild: number? = nil -- the one that was clicked once to buy what's missing
local overBuild: number? = nil
local sheet: Sheet.Sheet = {}
local drawn = ""
local version = 0

local function say(text: string)
	notice, noticeUntil = text, os.clock() + NOTICE
end

local function stash(): Items.Item?
	for _, root in InventoryClient.roots() do
		if Inventory.home(root) then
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
	local home = stash()
	if home then
		local records, now = TraderScreen.records()
		shop = PartShop.list(home, records, ProgressClient.get(), now)
	end
	guns, owned, where = {}, {}, {}
	local roots: { Items.Item } = {}
	local person = InventoryClient.person()
	for _, root in { person or false, stash() or false } :: { any } do
		if root then
			table.insert(roots, root)
		end
	end
	for _, root in roots do
		Inventory.walk(root, function(item)
			local def = Items.get(item.id)
			if def and def.gun and Gunsmith.moddable(item.id) then
				table.insert(guns, { item = item, worn = root == person })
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

local function current(): Items.Item?
	for _, gun in guns do
		if gun.item.uid == gunUid then
			return gun.item
		end
	end
	return if guns[1] then guns[1].item else nil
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
	STAGE = MenuPlace.where() * UNDER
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
	far.Enabled = open
	far.Parent = Lighting
	blur = far
	folder.Parent = workspace
	stage = folder
	furnish(folder)
	return folder
end

-- The room without a gun, while another page is open.
function GunsmithScreen.early()
	if stage == nil then
		build()
	end
end

-- Another part of the world is shown.
function GunsmithScreen.hide()
	if stage then
		stage:Destroy()
		stage = nil
	end
	if blur then
		blur:Destroy()
		blur = nil
	end
end

-- Its pictures only come for what is in view, and until then it is plain white. So
-- it is nearly clear for that long.
local function veil(root: Instance)
	local parts: { BasePart } = {}
	for _, part in root:GetDescendants() do
		if part:IsA("BasePart") then
			part.LocalTransparencyModifier = CLEAR
			table.insert(parts, part)
		end
	end
	local done = false
	local function lift()
		if not done then
			done = true
			for _, part in parts do
				part.LocalTransparencyModifier = 0
			end
		end
	end
	task.delay(PATIENCE, lift)
	task.spawn(function()
		ContentProvider:PreloadAsync(parts :: any)
		lift()
	end)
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
	if now ~= shown then
		shown = now
		if model then
			model:destroy()
			model = nil
		end
		local names = Pieces.needs(gun.id, gun)
		local here = Models.here(names)
		if not here then
			fresh = false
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
			-- Your soldier has it in the hands: its pictures are here.
			local held = if fresh then Figure.held() else nil
			fresh = false
			if held == nil or held.uid ~= gun.uid then
				veil(made.root)
			end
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
	open, fresh = true, true
	if blur then
		blur.Enabled = true
	end
	sure, coming, sureBuild = nil, nil, nil
	Net.event("TraderAsk"):FireServer("look")
	place, hover, over, overGun = nil, nil, nil, nil
	scroll, gunScroll, look = 0, 0, table.clone(START)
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
	if blur then
		blur.Enabled = false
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
	local gun = current()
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
	overGun = if under and under.name == "gun" and grabbed == nil then under.arg else nil
	overBuild = if under and under.name == "build" and grabbed == nil then under.arg else nil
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
			if over then over.holder .. over.slot else "",
			overGun or "",
			if hover then hover.part .. hover.holder .. hover.slot else "",
			tostring(all),
			sure or "",
			side or "",
			sureBuild or 0,
			overBuild or 0,
			scroll,
			gunScroll,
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
		if looseFor ~= `{version} {gun.uid}` then
			looseFor = `{version} {gun.uid}`
			loose, fits = GunsmithLayout.loose(gun, owned)
		end
		-- Somebody without any parts first sees what there is to get.
		local beside = side or if #loose > 0 then "yours" else "buy"
		if beside == "buy" and offersFor ~= looseFor then
			offersFor = looseFor
			offers = GunsmithLayout.offers(gun, owned, shop)
		end
		local home = stash()
		if savedFor ~= looseFor and home then
			savedFor, saved = looseFor, {}
			for i, build in builds do
				if build.id == gun.id then
					table.insert(saved, {
						index = i,
						item = Builds.make(build, gun.parts and gun.parts.magazine),
						plan = Builds.plan(gun, home, build, shop),
					})
				end
			end
		end
		local out = GunsmithLayout.solve({
			width = width,
			height = height,
			gun = gun,
			owned = owned,
			guns = guns,
			gunScroll = gunScroll,
			overGun = overGun,
			place = place,
			loose = loose,
			fits = fits,
			over = over,
			hover = hover,
			all = all,
			shop = shop,
			sure = sure,
			saved = saved,
			builds = beside == "builds",
			buying = beside == "buy",
			offers = offers,
			full = #builds >= Builds.MOST,
			overBuild = overBuild,
			sureBuild = sureBuild,
			scroll = scroll,
			look = look,
			notice = says,
			keys = Pointer.kind() == "mouse",
			money = home and Money.has(home),
			notes = notes,
			orders = orders,
		})
		sheet, most, mostGuns = out.sheet, out.most, out.mostGuns
		show(gun, out.camera, out.field)
	end
	return sheet
end

-- A part you don't have: the first click asks, the second one buys. It goes on the
-- gun as soon as it is in the stash.
local function buy(new: GunsmithLayout.Loose, gun: Items.Item)
	local sold = shop[new.part]
	local problem = Gunsmith.check(gun, new.holder, new.slot, Inventory.new(new.part, "new"))
	if sold == nil then
		say("No trader sells this")
	elseif problem then
		say(InventoryScreen.why(problem))
	elseif not sold.can then
		say(sold.why)
	elseif not sold.rich then
		say(TraderLayout.why("money"))
	elseif sure ~= new.part then
		sure = new.part
	elseif coming == nil or os.clock() > coming.till then
		sure = nil
		if place == nil then
			side = "buy" -- stays there, though the part that comes off is yours now
		end
		coming = { new = new, gun = gun.uid, till = os.clock() + WAIT }
		Net.event("TraderAsk"):FireServer("buy", sold.trader, sold.offer, 1)
	end
end

-- Puts a part of yours on, or takes the one off that is at the chosen place.
local function change(new: GunsmithLayout.Loose?)
	local gun = current()
	local at: GunsmithLayout.Place? = if new then { holder = new.holder, slot = new.slot } else place
	local to = gun and rootOf(gun.uid)
	if gun == nil or at == nil or to == nil then
		return
	end
	if new == nil then
		local problem = Gunsmith.check(gun, at.holder, at.slot)
		local home = stash() or InventoryClient.person()
		if problem then
			say(InventoryScreen.why(problem))
		elseif home then
			InventoryClient.ask("fit", home.uid, nil, to, at.holder, at.slot)
		end
		return
	end
	local mine = where[new.part]
	if mine == nil then
		buy(new, gun)
		return
	end
	local problem = Gunsmith.check(gun, at.holder, at.slot, Inventory.new(new.part, mine.uid))
	if problem then
		say(InventoryScreen.why(problem))
	else
		InventoryClient.ask("fit", mine.root, mine.uid, to, at.holder, at.slot)
	end
end

-- Puts a saved build on. What is missing for it is bought with a second click.
local function putBuild(index: number)
	local gun = current()
	for _, one in saved do
		if gun and one.index == index then
			local plan = one.plan
			if plan.why then
				say(`Missing: {plan.why}`)
			elseif #plan.lacking > 0 and plan.price > Money.has(stash() :: Items.Item) then
				say(TraderLayout.why("money"))
			elseif #plan.lacking > 0 and sureBuild ~= index then
				sureBuild = index
				return
			else
				Net.event("GunBuilds"):FireServer("put", index, gun.uid, #plan.lacking > 0)
			end
		end
	end
	sureBuild = nil
end

-- From a place to the whole gun, then off the page.
function GunsmithScreen.back(): boolean
	local was = place ~= nil
	place, scroll = nil, 0
	return was
end

-- False when the click leaves this page.
function GunsmithScreen.click(action: Sheet.Action): boolean
	if action.name ~= "part" or action.arg.part ~= sure then
		sure = nil
	end
	if action.name ~= "build" then
		sureBuild = nil
	end
	if action.name == "back" then
		return false
	elseif action.name == "place" then
		local to = action.arg
		local same = place and place.holder == to.holder and place.slot == to.slot
		place, scroll = if same then nil else to, 0
	elseif action.name == "all" then
		all, scroll = action.arg, 0
	elseif action.name == "gun" then
		gunUid = action.arg
		place, scroll, look = nil, 0, table.clone(START)
	elseif action.name == "part" then
		change(action.arg)
	elseif action.name == "builds" then
		side, scroll = action.arg, 0
	elseif action.name == "build" then
		putBuild(action.arg)
	elseif action.name == "save" then
		Net.event("GunBuilds"):FireServer("save", action.arg)
	elseif action.name == "forget" then
		Net.event("GunBuilds"):FireServer("forget", action.arg)
	elseif action.name == "off" then
		change(nil)
	end
	return true
end

GunsmithScreen.say = say

function GunsmithScreen.start()
	InventoryClient.onChanged(function()
		if open then
			-- The same gun stays in view, whatever moved.
			local gun = current()
			gunUid = gun and gun.uid
			gather()
			local bought = coming
			if bought and where[bought.new.part] then
				coming = nil
				if gunUid == bought.gun and os.clock() < bought.till then
					change(bought.new)
				end
			end
		end
	end)
	Net.event("TraderState").OnClientEvent:Connect(function()
		if open then
			task.defer(gather) -- after the traders page has taken it in
		end
	end)
	Net.event("GunBuilds").OnClientEvent:Connect(function(list: { Builds.Build }, why: string?)
		builds = list
		version += 1
		if open and why then
			say(if why == "money" then TraderLayout.why(why) else InventoryScreen.why(why))
		end
	end)
	Net.event("TraderNo").OnClientEvent:Connect(function(why: string)
		if open then
			coming = nil
			say(TraderLayout.why(why))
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
			place, scroll = nil, 0 -- a click beside everything
		end
	end)
	Pointer.onScrolled(function(pixels)
		if not open then
			return false
		end
		local column = GunsmithLayout.column(workspace.CurrentCamera.ViewportSize, Pointer.at().X)
		if column == "parts" then
			scroll = math.clamp(scroll + pixels, 0, most)
			return true
		elseif column == "guns" then
			gunScroll = math.clamp(gunScroll + pixels, 0, mostGuns)
			return true
		elseif Pointer.kind() == "mouse" then
			look.near = math.clamp(look.near * 1.12 ^ (-pixels / 90), 0.7, 4)
		end
		return false
	end)
end

return GunsmithScreen
