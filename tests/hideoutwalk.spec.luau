--!strict
-- Runs the hideout's own client file (client/HideoutPlace) on pretend services:
-- it builds the place, puts out the lamps and walks where the keys say.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local harness = require("./harness")
local instances = require("./instances")

local Hideout = harness.shared("Hideout")
local Place = harness.shared("Hideout/Place")
local Walk = harness.shared("Hideout/Walk")
local View = harness.shared("Hideout/View")

local Enum, V, CFrame = roblox.Enum, harness.Vector3, harness.CFrame

local function start(): any
	local world: any = { keys = {}, mouse = roblox.Vector2.new(0, 0), held = {}, steps = 0 }
	world.workspace = instances.new("Workspace")
	world.camera = instances.new("Camera")
	world.camera.CFrame, world.camera.FieldOfView = CFrame.new(), 70
	world.camera.WorldToViewportPoint = function(_, at: any)
		return at
	end
	world.workspace.CurrentCamera = world.camera
	world.lighting = instances.new("Lighting")
	for name, value in { Ambient = roblox.Color3.new(1, 0, 0), Brightness = 2, ClockTime = 14 } :: any do
		world.lighting[name] = value
	end
	-- A prop for every name: one part that glows, one that burns.
	local props = {}
	props.FindFirstChild = function(_, id: string): any
		local model = instances.new("Model", id)
		model.Clone = function()
			for _, name in { "glow", "flame", "paint" } do
				local part = instances.new("Part", name, model)
				part.Material = if name == "paint" then Enum.Material.Plastic else Enum.Material.Neon
				part.Color = roblox.Color3.new(1, 1, 1)
				part.CFrame = CFrame.new()
				part.Size = V.new(1, 1, 1)
				part.Transparency = 0
			end
			model.ScaleTo = function() end
			model.PivotTo = function() end
			return model
		end
		return model
	end
	world.here = true -- whether the models have come
	local function path(at: string): any
		return setmetatable({ path = at }, {
			__index = function(_, name)
				return path(if at == "" then name else `{at}/{name}`)
			end,
		})
	end
	local shared = path("")
	local services: { [string]: any } = {
		ContentProvider = { PreloadAsync = function() end },
		Lighting = world.lighting,
		MaterialService = { FindFirstChild = function() end },
		ReplicatedStorage = { Shared = shared },
		UserInputService = {
			GetGamepadState = function()
				return {}
			end,
			GetMouseDelta = function()
				return world.mouse
			end,
			IsKeyDown = function(_, key: any)
				return world.keys[key.Name] == true
			end,
		},
	}
	local load: (file: string) -> any
	local stubs: { [string]: any } = {
		["./Input"] = {
			held = function(name: string)
				return world.held[name] == true
			end,
		},
		["./HideoutRange"] = {
			holding = function()
				return false
			end,
			putDown = function() end,
			stand = function(there: boolean)
				world.there = there
			end,
			frame = function() end,
		},
		["./RangeTargets"] = {
			build = function() end,
			light = function(on: boolean)
				world.lever = on
			end,
		},
		["./Vision"] = {
			lift = function(ambient: any, exposure: number)
				return ambient, exposure
			end,
		},
		["./Models"] = {
			here = function()
				return world.here
			end,
			missing = function(name: string)
				return world.old and string.find(name, "cellar_") ~= nil
			end,
			with = function() end,
		},
		["./Warm"] = {
			surfaces = function()
				world.warm = (world.warm or 0) + 1
			end,
		},
		["./HideoutShow"] = { refresh = function() end },
		["./InventoryClient"] = {
			person = function()
				return { id = "person", parts = { backpack = { id = "daypack" } } }
			end,
		},
		["./ProgressClient"] = {
			get = function()
				return world.progress
			end,
		},
		["./Lying"] = {
			model = function(id: string, _, use: (any, any) -> ())
				local model = instances.new("Model", id)
				model.PivotTo = function() end
				world.lay = world.lay or {}
				table.insert(world.lay, id)
				use(model, V.one)
			end,
		},
		["./Mover"] = {},
		["./Pointer"] = {
			pan = function()
				return roblox.Vector2.new(100, 0)
			end,
		},
		["./Speed"] = {
			now = function()
				return { shadows = 2 }
			end,
		},
		["./Settings"] = {
			turn = function()
				return 1
			end,
		},
		["./Sfx"] = {
			at = function()
				world.steps += 1
			end,
		},
		["./Steps"] = {
			take = function()
				return {}
			end,
		},
	}
	function load(file: string): any
		local environment = setmetatable({
			game = {
				GetService = function(_, name: string)
					return assert(services[name], name)
				end,
			},
			workspace = world.workspace,
			Instance = { new = instances.new },
			CFrame = CFrame,
			Vector3 = V,
			Vector2 = roblox.Vector2,
			Color3 = roblox.Color3,
			Enum = Enum,
			warn = function() end,
			task = {
				spawn = function(act: () -> ())
					act()
				end,
			},
			os = {
				clock = function()
					return world.now or os.clock()
				end,
			},
			require = function(what: any)
				if what == "./Air" then
					return load("src/client/Air.luau")
				elseif what == "./HideoutAlive" then
					return load("src/client/HideoutAlive.luau")
				elseif type(what) == "string" then
					return assert(stubs[what], what)
				elseif what.path == "Map/Builder" then
					return load("src/shared/Map/Builder.luau")
				elseif what.path == "Models" then
					return {
						find = function(shelf: string, id: string): any
							return if shelf == "Props" then props:FindFirstChild(id) else nil
						end,
					}
				end
				return harness.shared(what.path)
			end,
		}, { __index = getfenv() })
		return luau.load(fs.readFile(file), { debugName = file, environment = environment :: any })()
	end
	world.place = load("src/client/HideoutPlace.luau")
	return world
end

local function count(world: any, class: string, test: (any) -> boolean): number
	local found = 0
	for _, thing in world.workspace:GetDescendants() do
		found += if thing.ClassName == class and test(thing) then 1 else 0
	end
	return found
end

local function on(light: any): boolean
	return light.Enabled ~= false
end

return {
	["nothing is built before its models have come, then all of it"] = function()
		local world = start()
		local state = Hideout.new()
		state.power = { on = true, left = 100, at = 0 }
		local function parts(): number
			return count(world, "Part", function()
				return true
			end)
		end
		world.here = false
		world.place.frame(0.02, state, "walk", nil, true)
		assert(parts() == 0, "a room without its models")
		world.here = true
		world.place.frame(0.02, state, "walk", nil, true)
		assert(parts() > 50 and count(world, "PointLight", on) > 0)
	end,
	["it is built room by room before anybody comes, and then shown at once"] = function()
		local world = start()
		local state = Hideout.new()
		state.power = { on = true, left = 100, at = 0 }
		local built, most, looks = 0, 0, 0
		local new = instances.new
		instances.new = function(class: string, name: string?, parent: any?): any
			built += if class == "Part" then 1 else 0
			return new(class, name, parent)
		end
		local function early()
			local before = built
			world.place.early(function()
				looks += 1
				return state
			end)
			most = math.max(most, built - before)
		end
		world.now = 10
		for _ = 1, 100 do
			world.now += 0.11
			early()
		end
		local all, asked = built, looks
		assert(all > 50 and most < all * 0.8, `{most} of {all} parts in one frame`)
		assert(#world.workspace:GetChildren() == 0, "it stands in the menu")
		assert(asked < 60, "it goes on for ever")
		assert(world.warm == 1, "its walls are grey at first")
		world.place.frame(0.02, state, "walk", nil, true)
		instances.new = new
		assert(built == all, `{built - all} parts were built only now`)
		assert(#world.workspace:GetChildren() == 1 and count(world, "PointLight", on) > 0)
	end,
	["what the last raid brought lies by the door, and goes with the next one"] = function()
		local world = start()
		local state = Hideout.new()
		local function raid(outcome: string, id: string?)
			world.lay = {}
			world.progress = {
				record = { last = { { outcome = outcome, things = if id then { { id = id } } else nil } } },
			}
			world.place.frame(0.02, state, "walk", nil, true)
			world.place.frame(0.02, state, "walk", nil, true)
		end
		world.place.frame(0.02, state, "walk", nil, true)
		local before = count(world, "Model", function(model: any)
			return model.Name == "bh9_cicada"
		end)
		assert(before == 0)
		raid("extracted", "bh9_cicada")
		assert(table.concat(world.lay, " ") == "bh9_cicada daypack", table.concat(world.lay, " "))
		world.lay = {}
		world.place.frame(0.02, state, "walk", nil, true)
		assert(#world.lay == 0, "it is laid down again every frame")
		raid("died")
		assert(#world.lay == 0, table.concat(world.lay, " "))
		local still = count(world, "Model", function(model: any)
			return model.Name == "bh9_cicada"
		end)
		assert(still == 0, "it is still there after a lost raid")
	end,
	["the lamps go out without power, the fires stay, and the light outside comes back"] = function()
		local world = start()
		local state = Hideout.new()
		state.rooms = { generator = 2, water = 1, workbench = 2, light = 3, heat = 2, still = 1 }
		state.power = { on = true, left = 100, at = 0 }
		local function lights(): number
			return count(world, "PointLight", on) + count(world, "SpotLight", on)
		end
		world.place.frame(0.02, state, "walk", nil, true)
		local all = lights()
		assert(all > 15, `{all} lights`)
		local function throws(light: any): boolean
			return light.Shadows
		end
		assert(
			count(world, "PointLight", throws) + count(world, "SpotLight", throws) == 2,
			"only the nearest"
		)
		local function grey(): number
			return world.lighting.Ambient.G
		end
		local bright = grey()
		state.power.on = false
		world.place.frame(0.02, state, "walk", nil, true)
		assert(grey() <= bright and grey() > bright * 0.95, "it gets dark at once")
		for _ = 1, 100 do
			world.place.frame(0.02, state, "walk", nil, true)
		end
		assert(grey() < bright * 0.9 and grey() > bright * 0.5, `{grey()} after {bright}`)
		assert(lights() > 2 and lights() < all / 2, `{lights()} of {all} still burn`)
		local neon = count(world, "Part", function(part)
			return part.Name == "glow" and part.Material == Enum.Material.Neon
		end)
		assert(neon == 0, "something glows")
		assert(count(world, "Part", function(part)
			return part.Name == "flame" and part.Material == Enum.Material.Neon
		end) > 0)
		local running = 0
		for _, thing in world.workspace:GetDescendants() do
			if thing:HasTag("Hum") and thing:GetAttribute("On") then
				local sound = thing:GetAttribute("Sound")
				assert(
					sound == "heater" or sound == "fire" or sound == "still" or sound == "clock",
					`{sound} runs without power`
				)
				running += 1
			end
		end
		assert(running > 0, "the stove went out")
		state.power.on = true
		world.place.frame(0.02, state, "walk", nil, true)
		world.place.frame(0.3, state, "walk", nil, true)
		local early = lights()
		for _ = 1, 40 do
			world.place.frame(0.1, state, "walk", nil, true)
		end
		assert(early < all and lights() == all, `{early}, then {lights()} of {all}`)
		world.place.hide()
		assert(world.lighting.Brightness == 2 and world.lighting.ClockTime == 14)
		assert(world.lighting.Ambient == roblox.Color3.new(1, 0, 0))
		assert(#world.workspace:GetChildren() == 0)
	end,
	["from above the ceiling is off, in a room it is on"] = function()
		local world = start()
		local state = Hideout.new()
		local function ceiling(): boolean
			return count(world, "Folder", function(folder)
				return string.find(folder.Name, "_lid", 1, true) ~= nil
			end) > 0
		end
		world.place.frame(0.02, state, "above", nil, false)
		assert(not ceiling() and world.camera.CFrame.Position.Y > 50)
		for _ = 1, 80 do
			world.place.frame(0.02, state, "room", "medical", false)
		end
		assert(ceiling() and world.camera.CFrame.Position.Y < 12)
		harness.near(world.camera.CFrame.Position.Z, -12.6, 0.01) -- as rooms drawn in one piece are looked at
		assert(world.camera.CFrame.LookVector.Z < -0.8, "not into the room")
		for _, spot in Place.spots do
			assert((world.place.spots()[spot.id] == nil) == (spot.behind ~= nil), spot.id)
		end
		state.rooms = { wall = 4 }
		for _, id in { "door", "gym", "hatch", "solar" } do -- a small one from a few steps back
			world.place.frame(2, state, "room", id, false)
			world.place.frame(0.02, state, "room", id, false)
			local eye, spot = world.camera.CFrame.Position, Place.spot(id)
			local far = math.sqrt((eye.X - spot.x) ^ 2 + (eye.Z - spot.z) ^ 2)
			assert(far > 3 and far < 12, `{id} from {far}`)
			assert(world.place.spots()[id].x)
		end
	end,
	["from above what is built lies in the light, what isn't in the shade"] = function()
		local world = start()
		local state = Hideout.new()
		state.rooms = { workbench = 2 }
		state.power = { on = true, left = 100, at = 0 }
		-- How dark the pane before a room is, 0 when there is none.
		local function dark(id: string): number
			local most = 0
			for _, part in world.workspace:GetDescendants() do
				if part.Parent and part.Parent.Name == "over" and part.Name == id then
					most = math.max(most, 1 - part.Transparency)
				end
			end
			return most
		end
		world.place.frame(0.02, state, "above", nil, false)
		world.place.frame(0.02, state, "above", nil, false)
		local water, floor = dark("water"), dark("floor")
		assert(dark("workbench") == 0 and water > floor and floor > 0.2, `{water} {floor}`)
		assert(dark("gym") == 0, "a pane before what nobody knows of")
		for _ = 1, 40 do
			world.place.frame(0.02, state, "above", nil, false, "water")
		end
		assert(dark("water") < water * 0.7, "the pointer lights it up")
		for _ = 1, 80 do
			world.place.frame(0.02, state, "room", "water", false)
		end
		assert(dark("water") == 0 and dark("floor") == 0 and dark("under") == 0, "not down there")
	end,
	["no two panes over the hideout overlap, and each covers its room"] = function()
		local rooms: any = {}
		for _, spot in Place.spots do
			rooms[spot.id] = { built = 0, busy = false, known = true }
		end
		local list = View.shade(rooms)
		for i, a in list do
			for j = i + 1, #list do
				local b = list[j]
				local x = (a.size[1] + b.size[1]) / 2 - math.abs(a.at[1] - b.at[1])
				local z = (a.size[2] + b.size[2]) / 2 - math.abs(a.at[3] - b.at[3])
				assert(x < 0.01 or z < 0.01, `{a.id} and {b.id}`)
			end
		end
		-- Between the eye and the middle of its floor.
		for _, spot in Place.spots do
			local _, deep = Place.size(spot)
			local x, z = Place.at(spot, 0, deep / 2)
			local high = list[1].at[2]
			local share = (View.EYE.Y - high) / (View.EYE.Y - spot.y)
			local px, pz = View.EYE.X + (x - View.EYE.X) * share, View.EYE.Z + (z - View.EYE.Z) * share
			local over = nil
			for _, pane in list do
				if
					math.abs(px - pane.at[1]) <= pane.size[1] / 2
					and math.abs(pz - pane.at[3]) <= pane.size[2] / 2
				then
					over = pane.id
				end
			end
			-- The small ones in the hall share its pane, and the range lies behind its door.
			local shares = spot.wide ~= nil and spot.x < Place.HALL.x
			assert(over == (if shares then nil else spot.id), `{spot.id} lies under {over}`)
		end
	end,
	["the way down goes in from the front, and from room to room under the ceiling"] = function()
		local world = start()
		local state = Hideout.new()
		state.rooms = { wall = 4 }
		world.place.frame(0.02, state, "above", nil, false)
		for _, spot in Place.spots do
			local way = {}
			for _ = 1, 80 do
				world.place.frame(0.02, state, "room", spot.id, false)
				table.insert(way, world.camera.CFrame.Position)
			end
			local last = way[#way]
			for i, at in way do
				local flat = math.sqrt((at.X - last.X) ^ 2 + (at.Z - last.Z) ^ 2)
				assert(at.Y > View.LOW or flat < 18, `{spot.id}: {flat} studs to go at {at.Y}`)
				assert(i == 1 or (at - way[i - 1]).Magnitude < 12, `{spot.id} jumps`)
				assert(i == 1 or at.Y <= way[i - 1].Y + 0.01, `{spot.id} goes up again`)
			end
			for _ = 1, 80 do
				world.place.frame(0.02, state, "above", nil, false)
			end
			assert((world.camera.CFrame.Position - View.EYE).Magnitude < 0.01)
		end
		for _, id in { "medical", "stash", "server", "water", "rest" } do
			for _ = 1, 80 do
				world.place.frame(0.02, state, "room", id, false)
				local high = world.camera.CFrame.Position.Y
				assert(id == "medical" or high <= View.LOW, `{id}: over the ceiling at {high}`)
			end
		end
	end,
	["keys walk you down the hall and into a room, and a new level is built round you"] = function()
		local world = start()
		local state = Hideout.new()
		local function go(seconds: number)
			for _ = 1, seconds * 50 do
				world.place.frame(0.02, state, "walk", nil, true)
			end
		end
		go(1)
		local from = world.camera.CFrame.Position
		assert(world.camera.CFrame.LookVector.X > 0.99, "not down the hall")
		world.keys.W = true
		go(1)
		local to = world.camera.CFrame.Position
		harness.near(to.X - from.X, 9, 0.5, "a second of walking")
		assert(world.steps > 0)
		world.held.sprint = true
		go(1)
		harness.near(world.camera.CFrame.Position.X - to.X, 15, 0.5, "a second of running")
		world.held.sprint = false
		-- Back or on to the stairs, up them, and into the workshop.
		world.keys.W = false
		local low = world.camera.CFrame.Position.Y
		local x = world.camera.CFrame.Position.X
		world.keys[if x < -22 then "W" else "S"] = true
		go(math.abs(x + 22) / 9)
		world.keys = { A = true }
		go(1.3)
		harness.near(world.camera.CFrame.Position.Y - low, Place.spot("workbench").y, 0.3, "up the stairs")
		world.keys = { W = true }
		go(1)
		world.keys = { A = true }
		go(0.5)
		assert(world.place.near() == "workbench", tostring(world.place.near()))
		-- Turning right by hand looks right.
		world.keys = {}
		world.mouse = roblox.Vector2.new(10, 0)
		go(0.1)
		world.mouse = roblox.Vector2.new(0, 0)
		assert(world.camera.CFrame.LookVector.Z > 0.05, "turned the wrong way")
		local before = #world.workspace:GetDescendants()
		state.rooms = { workbench = 3, stash = 4 }
		state.work = { water = 5 }
		go(0.1)
		assert(#world.workspace:GetDescendants() ~= before)
		assert(world.place.near() == "workbench" or world.camera.CFrame.Position.X < -40)
	end,
	["of several stations you can use the one you look at"] = function()
		local function at(x: number, z: number, tx: number, tz: number): string?
			return Walk.near(x, z, math.atan2(tx - x, tz - z))
		end
		assert(at(-42, 1.5, -48, 0) == "door", at(-42, 1.5, -48, 0))
		assert(at(-42, 1.5, -42, 6) == "light", at(-42, 1.5, -42, 6))
		assert(at(-24, 20, -48, 18) == "stash", at(-24, 20, -48, 18))
		assert(at(-24, 20, -11, 30) == "rest", at(-24, 20, -11, 30))
		-- Every one can be used from its middle, looking at its back.
		for _, spot in Place.spots do
			local _, deep = Place.size(spot)
			local x, z = Place.at(spot, 0, math.min(deep / 2, 6)) -- the water's stairs end there
			local tx, tz = Place.at(spot, 0, deep)
			assert(at(x, z, tx, tz) == spot.id, `{spot.id}: {at(x, z, tx, tz)}`)
		end
	end,
	["the range's switch puts out its lamps and no others, until you leave"] = function()
		local world = start()
		local state = Hideout.new()
		state.rooms.range, state.rooms.light = 3, 1
		state.power = { on = true, left = 1e6, at = 0 }
		local now = 0
		world.now = 0
		local function frame()
			now += 0.5
			world.now = now
			world.place.frame(0.5, state, "walk", nil, true)
		end
		-- The wash room is behind the range's wall and has a fire of its own.
		local function there(light: any): boolean
			local at = light.Parent.Position
			return at.X > 50 and math.abs(at.Z) < Place.RANGE.z
		end
		local function burning(inside: boolean): number
			return count(world, "PointLight", function(light: any)
				return light.Enabled ~= false and there(light) == inside
			end) + count(world, "SpotLight", function(light: any)
				return light.Enabled ~= false and there(light) == inside
			end)
		end
		frame()
		world.place.toRange()
		for _ = 1, 4 do
			frame()
		end
		assert(world.there and world.place.near() == "bench")
		local lamps, others, bright = burning(true), burning(false), world.lighting.Ambient.R
		assert(lamps > 2 and others > 2, `{lamps} {others}`)
		world.place.press()
		frame()
		assert(burning(true) == 0 and burning(false) == others, `{burning(true)} {burning(false)}`)
		assert(world.lighting.Ambient.R < bright / 5 and world.lever == false)
		world.keys.S = true
		for _ = 1, 8 do
			frame()
		end
		assert(not world.there and burning(true) == lamps, "they left it in the dark")
	end,
	["whoever looks at a station from some way off gets its name, not the neighbour's"] = function()
		for _, spot in Place.spots do
			if Place.size(spot) and spot.y == 0 then
				local _, deep = Place.size(spot)
				local bx, bz = Place.at(spot, 0, deep)
				for _, back in { -8, -5, -2, 1 } do
					local x, z = Place.at(spot, 0, back)
					local near = Walk.near(x, z, math.atan2(bx - x, bz - z))
					assert(near == spot.id, `{spot.id} from {back} off is {near}`)
				end
			end
		end
	end,
}
