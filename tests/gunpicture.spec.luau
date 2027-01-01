--!strict
-- The picture of a gun shows what is really on it: which guns need a picture of
-- their own, and the real client/GunPicture and client/SheetView that draw it.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")

local harness = require("./harness")
local instances = require("./instances")
local Gunsmith = harness.shared("Gunsmith")
local Inventory = harness.shared("Inventory")
local Items = harness.shared("Items")
local LootRoll = harness.shared("Inventory/LootRoll")
local Shown = harness.shared("Inventory/Shown")
local Traders = harness.shared("Traders")
local Vector3, CFrame = roblox.Vector3, roblox.CFrame

local ID = "ar556_sentry"
local count = 0
local function uid(): string
	count += 1
	return `g{count}`
end

local function whole(id: string): any
	local gun = Traders.make(id, uid)
	local magazine = LootRoll.magazineFor(id)
	if magazine and Shown.empty(gun) then
		gun.parts = gun.parts or {}
		gun.parts.magazine = Inventory.new(magazine.id, uid())
	end
	return gun
end

local function put(gun: any, holder: any, slot: string, id: string)
	local _, problem = Gunsmith.swap(gun, holder.uid, slot, Inventory.new(id, uid()))
	assert(problem == nil, `{id}: {problem}`)
end

-- The client files with a library of models that come when `world.come` runs.
local function start(): any
	local beat = instances.signal()
	local assets = instances.new("Folder", "Assets")
	local world: any = { now = 0, waits = {}, made = 0, assets = assets }
	local loaded: { [string]: any } = {
		["./Input"] = {
			show = function(text)
				return text
			end,
		},
		["./Models"] = {
			find = function(shelf, id)
				local models = assets:FindFirstChild(shelf)
				return models and models:FindFirstChild(id)
			end,
		},
	}
	local function with(act: () -> ())
		if world.here then
			act()
		else
			table.insert(world.waits, act)
		end
	end
	loaded["./Models"].with = function(_, act)
		with(act)
	end
	loaded["./Models"].light = function(_, _, act)
		with(act)
	end
	local function path(at: string): any
		return setmetatable({ path = at }, {
			__index = function(_, name)
				return path(if at == "" then name else `{at}/{name}`)
			end,
		})
	end
	local environment
	local function load(name: string): any
		local run = luau.load(luau.compile(fs.readFile(`src/client/{name}.luau`)), {
			debugName = name,
			environment = environment,
		})
		return (run :: any)()
	end
	environment = setmetatable({
		CFrame = CFrame,
		Vector3 = Vector3,
		Vector2 = roblox.Vector2,
		UDim2 = roblox.UDim2,
		UDim = roblox.UDim,
		Color3 = roblox.Color3,
		Font = roblox.Font,
		Enum = roblox.Enum,
		ColorSequence = roblox.ColorSequence,
		NumberSequence = roblox.NumberSequence,
		NumberSequenceKeypoint = roblox.NumberSequenceKeypoint,
		os = {
			clock = function()
				return world.now
			end,
		},
		task = {
			spawn = function(run)
				run()
			end,
		},
		Instance = {
			new = function(class)
				if class == "ViewportFrame" then
					world.made += 1
				end
				return instances.new(class, class)
			end,
		},
		game = {
			GetService = function(_, service)
				return if service == "RunService"
					then { Heartbeat = beat }
					elseif service == "ContentProvider" then { PreloadAsync = function() end }
					else { Shared = path("") }
			end,
		},
		require = function(what: any)
			local name = if type(what) == "string" then what else what.path
			if type(what) == "string" and loaded[name] == nil then
				loaded[name] = load(string.sub(name, 3))
			end
			return loaded[name] or harness.shared(name)
		end,
	}, { __index = getfenv() }) :: any
	function world.model(shelf: string, id: string, pieces: { [string]: any })
		local folder = assets:FindFirstChild(shelf) or instances.new("Folder", shelf, assets)
		local model = instances.new("Model", id, folder)
		for name, size in pieces do
			local part = instances.new("Part", name, model)
			part.CFrame, part.Size = CFrame.new(), size
		end
	end
	function world.come()
		world.here = true
		local waits = world.waits
		world.waits = {}
		for _, act in waits do
			act()
		end
	end
	function world.frames(count: number)
		for _ = 1, count do
			world.frame()
		end
	end
	function world.frame()
		world.now += 0.016
		beat.fire(0.016)
	end
	world.picture = load("GunPicture")
	loaded["./GunPicture"] = world.picture
	world.page = instances.new("Frame", "page")
	world.view = load("SheetView").new(world.page)
	return world
end

local function sheet(guns: { string? }, from: number?): { any }
	local list = {}
	for i, gun in guns do
		table.insert(list, {
			x = 0,
			y = i * 100 + (from or 0),
			w = 240,
			h = 90,
			picture = ID,
			gun = if gun == "" then nil else gun,
		})
	end
	return list
end

-- The pieces of the gun that can be seen in a row, or nil for the still picture.
local function seen(world: any, row: number): { [string]: boolean }?
	local box = world.page.children[row]
	local frame = box:FindFirstChildOfClass("ViewportFrame")
	local image = box:FindFirstChildOfClass("ImageLabel")
	if frame == nil or not frame.Visible or frame.ImageTransparency > 0.9 then
		assert(image == nil or image.Visible, "a gun with no picture at all")
		return nil
	end
	assert(image == nil or not image.Visible, "the still picture is behind the real gun")
	local names = {}
	for _, part in frame:GetDescendants() do
		if part:IsA("BasePart") then
			names[part.Name] = true
		end
	end
	return names
end

return {
	["only a gun as it is on its still picture has that one"] = function()
		for _, def in Items.list do
			if def.gun then
				local gun = whole(def.id)
				assert(Shown.of(gun) == nil, `{def.id} is as its picture shows it, and has another one`)
				if Shown.empty(Inventory.new(def.id, uid())) then
					gun.parts.magazine = nil
					assert(Shown.of(gun), `{def.id} has a magazine on its picture and none in it`)
					assert(Shown.new(def.id) == Shown.of(gun), `{def.id} from a trader has a magazine in`)
				else
					assert(Shown.new(def.id) == nil, `{def.id} has no magazine to leave out`)
				end
			else
				assert(Shown.of({ uid = "x", id = def.id }) == nil, `{def.id} is no gun`)
			end
		end
	end,

	["every part that goes on or off changes the picture, rounds don't"] = function()
		local gun = whole(ID)
		gun.parts.magazine.rounds = table.create(12, "ammo_556_fmj")
		gun.chamber = "ammo_556_fmj"
		assert(Shown.of(gun) == nil, "rounds can't be seen from outside")
		local before = {}
		local function changed(what: string)
			local text = Shown.of(gun)
			assert(text and not table.find(before, text), `{what} can't be seen`)
			table.insert(before, text)
			assert(Shown.text(ID, text) == text)
		end
		put(gun, gun, "muzzle", "supp_556")
		changed("a suppressor")
		put(gun, gun, "optic", "optic_holo_mini")
		changed("a sight")
		put(gun, gun.parts.handguard, "bottom", "grip_vert_tread")
		changed("a grip under the handguard")
		gun.parts.magazine = nil
		changed("a missing magazine")
		assert(Shown.empty(gun))
	end,

	["the still picture stays until the real gun is there, and that one has no magazine it doesn't have"] = function()
		local world = start()
		world.model("Guns", ID, {
			Receiver = Vector3.new(0.2, 0.4, 1),
			Barrel = Vector3.new(0.1, 0.1, 3),
			Magazine = Vector3.new(0.1, 0.8, 0.3),
		})
		local gun = whole(ID)
		gun.parts.magazine = nil
		local draw = sheet({ Shown.of(gun) :: string })
		world.view:draw(draw)
		assert(seen(world, 1) == nil, "a gun without models")
		world.come()
		world.frame()
		assert(seen(world, 1) == nil, "its surfaces can't be there yet, the cell is empty")
		local frame = world.page.children[1]:FindFirstChildOfClass("ViewportFrame")
		assert(frame.Visible and frame.ImageTransparency < 1, "nobody draws it, so they never come")
		world.frames(20)
		local names = seen(world, 1)
		assert(names and names.Receiver and names.Barrel, "the real gun didn't come")
		assert(not names.Magazine, "a bare gun has a magazine")
		-- As it is on the still picture again.
		world.view:draw(sheet({ "" }))
		assert(seen(world, 1) == nil, "the old gun is still there")
	end,

	["a gun that gets another part never turns into a third one on the way"] = function()
		local world = start()
		world.model("Guns", ID, { Receiver = Vector3.new(0.2, 0.4, 1) })
		world.here = true
		world.view:draw(sheet({ `{ID};muzzle=part1` }))
		world.frames(30)
		local box = world.page.children[1]
		local image = box:FindFirstChildOfClass("ImageLabel")
		world.view:draw(sheet({ `{ID};muzzle=part2` }))
		for i = 1, 40 do
			local full = 0
			for _, each in box:GetChildren() do
				if each.ClassName == "ViewportFrame" and each.Visible and each.ImageTransparency < 0.9 then
					full += 1
				end
			end
			assert(full == 1 and not image.Visible, `{full} guns in frame {i}`)
			world.frame()
		end
		world.view:draw(sheet({ "" }))
		assert(image.Visible and box:FindFirstChildOfClass("ViewportFrame") == nil)
	end,

	["a list that moves takes its pictures along"] = function()
		local world = start()
		world.model("Guns", ID, { Receiver = Vector3.new(0.2, 0.4, 1) })
		world.here = true
		local guns = {}
		for i = 1, 12 do
			table.insert(guns, `{ID};muzzle=part{i}`)
		end
		world.view:draw(sheet(guns))
		local first = 0
		for i = 1, 12 do
			local frame = world.page.children[i]:FindFirstChildOfClass("ViewportFrame")
			first += if frame.Visible then 1 else 0
		end
		assert(first > 0 and first < 12, `{first} guns were built in one frame`)
		world.frames(40)
		for i = 1, 12 do
			assert(seen(world, i), `gun {i} never came`)
		end
		local made = world.made
		table.remove(guns, 1)
		table.insert(guns, "") -- all of them one row up
		world.view:draw(sheet(guns))
		for i = 1, 11 do
			assert(seen(world, i), `gun {i} was lost when the list moved`)
		end
		assert(world.made == made, "guns were built again for nothing")
		world.view:draw({})
		world.view:draw(sheet(guns))
		assert(world.made == made, "a page that opens again builds its guns again")
	end,

	["they are drawn anew when their page opens again, and hardly ever while it is open"] = function()
		local world = start()
		world.model("Guns", ID, { Receiver = Vector3.new(0.2, 0.4, 1) })
		world.here = true
		local screen = instances.new("ScreenGui")
		screen.Enabled = true
		world.page.Parent = screen
		local guns = {}
		for i = 1, 6 do
			table.insert(guns, `{ID};muzzle=part{i}`)
		end
		world.view:draw(sheet(guns))
		local cameras = {}
		for _, thing in world.page:GetDescendants() do
			if thing.ClassName == "Camera" then
				table.insert(cameras, thing)
			end
		end
		assert(#cameras == 6)
		-- How often each of them was moved in that many frames.
		local function moves(frames: number): (number, number)
			local least, all = math.huge, 0
			local count: { number }, last: { any } = {}, {}
			for i, camera in cameras do
				count[i], last[i] = 0, camera.CFrame
			end
			for _ = 1, frames do
				world.frame()
				for i, camera in cameras do
					count[i] += if camera.CFrame ~= last[i] then 1 else 0
					last[i] = camera.CFrame
				end
			end
			for _, times in count do
				least, all = math.min(least, times), all + times
			end
			return least, all
		end
		moves(40)
		local _, open = moves(60)
		assert(open == 0, `{open} drawn in a second for nothing`)
		screen.Enabled = false
		local _, shut = moves(200)
		assert(shut == 0, "somebody draws what nobody sees")
		screen.Enabled = true
		local least = moves(8)
		assert(least == 1, "one stays empty when the page opens again")
	end,

	["it fits into its cell, lying and turned"] = function()
		local world = start()
		world.model("Guns", ID, { Receiver = Vector3.new(0.2, 0.8, 4) })
		world.here = true
		for _, turned in { false, true } do
			local w, h = if turned then 90 else 240, if turned then 240 else 90
			local shot = world.picture.take(ID, w, h, turned)
			world.frame()
			world.picture.fit(shot, w, h, turned)
			local camera = shot.camera
			local slope = math.tan(math.rad(camera.FieldOfView / 2))
			local most, up = 0, 0
			for _, x in { -0.1, 0.1 } do
				for _, y in { -0.4, 0.4 } do
					for _, z in { -2, 2 } do
						local at = camera.CFrame:PointToObjectSpace(Vector3.new(x, y, z))
						local high = at.Y / -at.Z / slope
						most = math.max(most, math.abs(high), math.abs(at.X / -at.Z / slope) * h / w)
						if z < 0 then
							up = if turned then high else at.X
						end
					end
				end
			end
			assert(most < 1 and most > 0.9, `it fills {most} of its cell`)
			assert(up > 0, "the muzzle points the wrong way")
		end
	end,
}
