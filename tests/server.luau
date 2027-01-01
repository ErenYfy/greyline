--!strict
-- A pretend Roblox server for specs: enough of the engine to run the real
-- server files with fake players, a fake clock and remotes that record what
-- was sent. Each `new()` is a fresh server. Servers made with the same `shared`
-- table are one published game: they share saves and memory.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local serde = require("@lune/serde")
local roblox = require("@lune/roblox")
local harness = require("./harness")
local cloud = require("./cloud")
local instances = require("./instances")
local wire = require("./wire")

local signal = instances.signal

local Server = {}
Server.EPOCH = 1_800_000_000

local servers = 0

local function deepCopy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for key, inner in value do
		copy[key] = deepCopy(inner)
	end
	return copy
end

type Shared = {
	saved: { [string]: any },
	memory: { [string]: any },
	market: { [string]: any },
	boards: { [string]: { [string]: number } }, -- the ordered stores, by name
	messages: { [string]: { any } }, -- to players who aren't there
	handlers: { [string]: any },
	counts: { [string]: number }, -- how often each save was opened
	sessions: { [string]: any }, -- who has whose save open
	places: { lobby: number, raid: number }?, -- published, so people can travel
	now: number?, -- the clock of the next server
	cloud: cloud.Cloud?, -- stores that take time and fail, and the real ProfileStore on them
}

function Server.shared(): Shared
	return {
		saved = {},
		memory = {},
		market = {},
		boards = {},
		messages = {},
		handlers = {},
		sessions = {},
		counts = {},
	}
end

-- The names of all messages, from the real file.
local function netNames(): any
	local environment: any = {
		game = {
			GetService = function(_, name: string)
				return if name == "RunService"
					then {
						IsServer = function()
							return true
						end,
					}
					else instances.new("Folder")
			end,
		},
		Instance = { new = instances.new },
	}
	setmetatable(environment, { __index = getfenv() })
	local file = "src/shared/Net.luau"
	return luau.load(fs.readFile(file), { debugName = file, environment = environment })()
end

-- As it is now: what is on its way doesn't change any more.
local function copied(value: any): any
	if type(value) ~= "table" or getmetatable(value) then
		return value
	end
	local made = {}
	for key, inner in value do
		made[key] = copied(inner)
	end
	return made
end

function Server.new(together: Shared?): any
	local shares = together or Server.shared()
	harness.shared("Raid/Rules").COUNT = 0 -- a spec about the countdown sets its own
	local world: any =
		{ now = shares.now or 100, sent = {}, players = {}, tasks = {}, trips = {}, lines = {} }
	world.saved = shares.saved
	world.messages = shares.messages
	-- Nobody can travel until a spec fills these in.
	world.places = shares.places or { lobby = 0, raid = 0 }
	servers += 1
	world.job = `job{servers}`

	-- task.wait and task.delay on a clock the spec moves.
	local function resume(thread: thread, ...: any)
		local ok, problem = coroutine.resume(thread, ...)
		if not ok then
			error(`{problem}\n{debug.traceback(thread)}`, 0)
		end
	end
	local fakeTask = {
		spawn = function(f: any, ...: any)
			local thread = if type(f) == "thread" then f else coroutine.create(f)
			resume(thread, ...)
			return thread
		end,
		wait = function(seconds: number?)
			table.insert(world.tasks, { at = world.now + (seconds or 0), thread = coroutine.running() })
			return coroutine.yield()
		end,
		delay = function(seconds: number, f: () -> ())
			table.insert(world.tasks, { at = world.now + seconds, thread = coroutine.create(f) })
		end,
	}

	local heartbeat = signal()
	function world.pass(seconds: number)
		local stop = world.now + seconds
		while world.now < stop - 1e-9 do
			local dt = world.frame or 1 / 60
			world.now += dt
			-- Their screens show the raid at once, but for those with `blind` (client/Curtain).
			for _, player in world.players do
				if player.Character ~= player.seen and not player.blind then
					player.seen = player.Character
					player.sees = world.now + 0.05
				elseif player.sees and world.now >= player.sees and not player.blind then
					player.sees = nil
					world.ask(player, "RaidSeen")
				end
			end
			if world.physics then
				world.physics(dt)
			end
			heartbeat.fire(dt)
			local due = {}
			for i = #world.tasks, 1, -1 do
				if world.tasks[i].at <= world.now then
					table.insert(due, 1, table.remove(world.tasks, i))
				end
			end
			for _, job in due do
				resume(job.thread)
			end
		end
	end

	local remotes: { [string]: any } = {}
	local names = netNames()
	local net = {
		names = names.names,
		fromClient = names.fromClient,
		event = function(name: string)
			remotes[name] = remotes[name]
				or {
					OnServerEvent = signal(),
					FireClient = function(_, player, ...)
						for i = 1, select("#", ...) do
							wire.check((select(i, ...)), `{name}({i})`)
						end
						local args = if world.copies then copied({ ... }) else { ... }
						table.insert(world.sent, { to = player, name = name, args = args, at = world.now })
					end,
					FireAllClients = function(_, ...)
						for i = 1, select("#", ...) do
							wire.check((select(i, ...)), `{name}({i})`)
						end
						for _, player in world.players do
							table.insert(world.sent, { to = player, name = name, args = { ... } })
						end
					end,
				}
			return remotes[name]
		end,
	}
	world.net = net
	function world.ask(player: any, name: string, ...: any)
		net.event(name).OnServerEvent.fire(player, ...)
	end
	-- The last message of one kind a player got.
	function world.last(player: any, name: string): any
		for i = #world.sent, 1, -1 do
			local message = world.sent[i]
			if message.to == player and message.name == name then
				return message.args
			end
		end
		return nil
	end

	local playersService: any = { PlayerAdded = signal(), PlayerRemoving = signal() }
	function playersService.CreateHumanoidModelFromDescriptionAsync()
		assert(not world.noBodies, "no body")
		world.lastBody = instances.fresh(nil, nil) -- an enemy's or a mannequin's
		return world.lastBody
	end
	function playersService.GetPlayers()
		return table.clone(world.players)
	end
	local function playerBy(test: (any) -> boolean): any
		for _, player in world.players do
			if test(player) then
				return player
			end
		end
		return nil
	end
	function playersService.GetPlayerByUserId(_, id)
		return playerBy(function(player)
			return player.UserId == id
		end)
	end
	function playersService.GetPlayerFromCharacter(_, character)
		return playerBy(function(player)
			return player.Character == character
		end)
	end

	-- Teleports only get written down; `world.stuck` makes them fail.
	local teleport: any = { TeleportInitFailed = signal() }
	function teleport.TeleportAsync(_, place, players, options)
		assert(not world.stuck, "teleport failed")
		for _, player in players do
			if not world.silent then
				table.insert(world.trips, { player = player, place = place, options = options })
			end
		end
	end
	-- Who is in another server of the game: world.playing[id] = { place, job }.
	function teleport.GetPlayerPlaceInstanceAsync(_, id: number)
		local at = assert((world.playing or {})[id], "offline")
		return false, nil, at[1], at[2]
	end
	world.teleport = teleport
	local memory: any = {}
	function memory.UpdateAsync(_, key, change, expires)
		assert(not world.noMemory and expires, "memory store failed")
		local new = change(shares.memory[key])
		assert(new == nil or #serde.encode("json", new) < 32_000, "too big for the memory store")
		if new ~= nil then
			shares.memory[key] = new
		end
		return new
	end
	function memory.SetAsync(_, key, value, expires)
		assert(not world.noMemory and expires, "memory store failed")
		wire.check(value, "memory", true)
		shares.memory[key] = deepCopy(value)
	end
	function memory.RemoveAsync(_, key)
		assert(not world.noMemory, "memory store failed")
		shares.memory[key] = nil
	end
	function memory.GetAsync(_, key)
		assert(not world.noMemory, "memory store failed")
		return shares.memory[key]
	end

	-- Like the real one: what is stored is a copy, and changes may run twice.
	local market: any = {}
	function market.GetAsync(_, key)
		assert(not world.noMarket, "data store failed")
		return serde.decode("json", serde.encode("json", shares.market[key] or {}))
	end
	function market.UpdateAsync(_, key, change)
		assert(not world.noMarket, "data store failed")
		change(market.GetAsync(nil, key))
		shares.market[key] = change(market.GetAsync(nil, key))
		return market.GetAsync(nil, key)
	end

	local profileStore: any = { IsClosing = false }
	local counts = shares.counts
	function profileStore.New(_: string, template: any)
		return {
			-- Straight to whoever is there, or kept until they come.
			MessageAsync = function(_, key: string, message: any)
				-- It stays until somebody says that it is done.
				shares.messages[key] = shares.messages[key] or {}
				local waiting = shares.messages[key]
				table.insert(waiting, message)
				if shares.handlers[key] then
					shares.handlers[key](message, function()
						table.remove(waiting, table.find(waiting, message))
					end)
				end
				return true
			end,
			StartSessionAsync = function(_, key: string)
				-- Another server that still has it saves once more and lets go.
				local other = shares.sessions[key]
				if other then
					other.OnLastSave.fire("External")
					other.EndSession()
				end
				-- Like the real one's Reconcile: what is missing comes from a copy of the template.
				local profile: any = { Data = deepCopy(world.saved[key] or {}) }
				local function fill(data: any, from: any)
					for name, value in from do
						if data[name] == nil then
							data[name] = deepCopy(value)
						elseif type(data[name]) == "table" and type(value) == "table" then
							fill(data[name], value)
						end
					end
				end
				fill(profile.Data, template)
				world.saved[key] = profile.Data
				function profile.MessageHandler(_, handler)
					local waiting = shares.messages[key] or {}
					for _, message in table.clone(waiting) do
						handler(message, function()
							table.remove(waiting, table.find(waiting, message))
						end)
					end
					shares.handlers[key] = handler
				end
				counts[key] = (counts[key] or 0) + 1
				profile.SessionLoadCount = counts[key]
				profile.OnSessionEnd, profile.OnLastSave = signal(), signal()
				function profile.AddUserId() end
				function profile.Reconcile()
					fill(profile.Data, template)
				end
				function profile.IsActive()
					return shares.sessions[key] == profile
				end
				profile.OnAfterSave = signal()
				function profile.Save()
					wire.check(profile.Data, "save", true)
					profile.OnAfterSave.fire(profile.Data)
				end
				function profile.EndSession()
					if shares.sessions[key] == profile then
						wire.check(profile.Data, "save", true)
						shares.sessions[key], shares.handlers[key] = nil, nil
						profile.OnSessionEnd.fire()
						profile.OnAfterSave.fire(profile.Data)
					end
				end
				shares.sessions[key] = profile
				return profile
			end,
		}
	end
	world.profileStore = profileStore

	local lighting = instances.new("Lighting")
	lighting.ClockTime = 12
	world.lighting = lighting
	local uids = 0
	local said = signal()
	world.says = said -- what the server's log hears: text, kind
	local services: { [string]: any } = {
		LogService = { MessageOut = said },
		ReplicatedFirst = {
			GetAttribute = function(_, name)
				return if name == "Place" then world.place else nil
			end,
		},
		Stats = {
			GetTotalMemoryUsageMb = function()
				return 812.4
			end,
		},
		Players = playersService,
		TeleportService = teleport,
		-- Names with "bad" in them come back as hashes; `world.noFilter` makes it fail.
		TextService = {
			FilterStringAsync = function(_, text: string)
				assert(not world.noFilter, "filter failed")
				return {
					GetNonChatStringForBroadcastAsync = function()
						return (string.gsub(text, "bad", "###"))
					end,
				}
			end,
		},
		MemoryStoreService = {
			GetHashMap = function()
				return memory
			end,
		},
		DataStoreService = {
			GetDataStore = function(_, name: string)
				if name == "TestNotes_1" and world.stores then
					return {
						SetAsync = function(_, key: string, value: any)
							assert(#key <= 50, "a store takes 50 letters")
							world.stores[name] = world.stores[name] or {}
							world.stores[name][key] = serde.decode("json", serde.encode("json", value))
						end,
					}
				end
				return market
			end,
			-- Like the real one: whole numbers only, the pages come sorted.
			GetOrderedDataStore = function(_, name: string)
				local store: any = {}
				function store.SetAsync(_, key: string, value: number)
					assert(type(value) == "number" and value % 1 == 0, `{value} on the board {name}`)
					shares.boards[name] = shares.boards[name] or {}
					shares.boards[name][key] = value
				end
				function store.GetSortedAsync(_, up: boolean, size: number)
					assert(size >= 1 and size <= 100 and size % 1 == 0, "page size")
					local rows = {}
					for key, value in shares.boards[name] or {} do
						table.insert(rows, { key = key, value = value })
					end
					table.sort(rows, function(a, b)
						if a.value == b.value then
							return a.key < b.key
						end
						return (a.value < b.value) == up
					end)
					return {
						GetCurrentPage = function()
							return table.move(rows, 1, math.min(size, #rows), 1, {})
						end,
					}
				end
				return store
			end,
		},
		HttpService = {
			GenerateGUID = function()
				uids += 1
				return `{world.job}_{uids}`
			end,
			JSONEncode = function(_, value: any)
				return serde.encode("json", value)
			end,
			JSONDecode = function(_, text: string)
				return serde.decode("json", text)
			end,
		},
		PhysicsService = {
			RegisterCollisionGroup = function() end,
			CollisionGroupSetCollidable = function() end,
		},
		Debris = {
			AddItem = function(_, thing)
				thing:Destroy()
			end,
		},
		Lighting = lighting,
		MaterialService = {
			FindFirstChild = function() end, -- no surface pictures here
		},
		-- Straight there, unless the spec knows the way.
		PathfindingService = {
			CreatePath = function(_, agent: any)
				local path: any = { Status = roblox.Enum.PathStatus.NoPath }
				local points = {}
				function path.ComputeAsync(_, from: any, to: any)
					points = {}
					local way = if world.path then world.path(from, to, agent) else { to }
					for _, point in way or {} do
						table.insert(
							points,
							{ Position = point, Action = roblox.Enum.PathWaypointAction.Walk }
						)
					end
					table.insert(points, 1, { Position = from, Action = roblox.Enum.PathWaypointAction.Walk })
					path.Status = if way then roblox.Enum.PathStatus.Success else path.Status
				end
				function path.GetWaypoints()
					return points
				end
				return path
			end,
		},
		TweenService = {
			Create = function(_, thing: any, _: any, goal: { [string]: any })
				return {
					Play = function()
						for key, value in goal do
							thing[key] = value
						end
					end,
				}
			end,
		},
		AssetService = {
			GetGamePlacesAsync = function()
				local all = { { Name = "Halvard", PlaceId = world.places.lobby } }
				if world.places.raid ~= 0 then
					table.insert(all, { Name = "Halvard Raid", PlaceId = world.places.raid })
				end
				return {
					IsFinished = true,
					GetCurrentPage = function()
						return all
					end,
				}
			end,
		},
		RunService = {
			Heartbeat = heartbeat,
			IsStudio = function()
				return false
			end,
		},
	}

	-- Everything the stores do goes through the cloud, on this server's clock.
	local closing: { () -> () } = {}
	if shares.cloud then
		local stores, messaging = cloud.services(shares.cloud, fakeTask)
		stores.GetOrderedDataStore = services.DataStoreService.GetOrderedDataStore
		services.DataStoreService, services.MessagingService = stores, messaging
	end
	-- The server shuts down in good order. Everyone in it is thrown out.
	function world.close()
		for _, callback in closing do
			fakeTask.spawn(callback)
		end
	end

	-- `ReplicatedStorage.Shared.Guns` turns into the path "Shared/Guns".
	local function path(at: string): any
		return setmetatable({ path = at }, {
			__index = function(_, name)
				if name == "FindFirstChild" then
					return function(_, model: string)
						return if world.models then world.models[model] else nil -- none unless a spec brings them
					end
				end
				return path(`{at}/{name}`)
			end,
		})
	end
	services.ReplicatedStorage = path("")
	services.ServerScriptService = path("")

	local loaded: { [string]: any } = {}
	local load: (string) -> any
	local space = instances.new("Workspace")
	local floor = instances.new("Part")
	floor.CFrame, floor.Size = roblox.CFrame.new(0, -1, 0), roblox.Vector3.new(4000, 2, 4000)
	space.Raycast = function(_, from: any, move: any, params: any)
		if world.wall then
			local hit = world.wall(from, move, params)
			if hit then
				hit.Instance = hit.Instance or floor
				hit.Material = hit.Material or roblox.Enum.Material.Concrete
				hit.Distance = hit.Distance or if hit.Position then (hit.Position - from).Magnitude else nil
			end
			return hit
		end
		-- Flat ground at zero, for whoever asks what they stand on.
		local down = move.X == 0 and move.Z == 0 and move.Y < 0 and from.Y >= 0
		if down and from.Y + move.Y <= 0 then
			return {
				Instance = floor,
				Position = roblox.Vector3.new(from.X, 0, from.Z),
				Material = roblox.Enum.Material.Concrete,
				Normal = roblox.Vector3.new(0, 1, 0),
				Distance = from.Y,
			}
		end
		return nil
	end
	-- Many lines next to each other, close enough for thin walls.
	space.Blockcast = function(_, from: any, size: any, move: any, params: any)
		local steps = if world.wall then 8 else 1
		for i = -steps, steps do
			for k = -steps, steps do
				local side = roblox.Vector3.new(i / steps * size.X / 2, 0, k / steps * size.Z / 2)
				local hit = space:Raycast(from.Position + side, move, params)
				if hit then
					return hit
				end
			end
		end
		return nil
	end
	space.GetPartBoundsInBox = function(_, at: any, size: any)
		return if world.room then world.room(at, size) else {}
	end
	space.GetServerTimeNow = function()
		return Server.EPOCH + world.now
	end
	-- Specs play on the flat test range, not on the map.
	space:SetAttribute("TestRange", true)
	space.Gravity = 196.2
	world.workspace = space
	local storage = instances.new("Folder") -- what clients never see
	services.ServerStorage = storage
	-- Everything on the server with this tag, seen by clients or not.
	function world.tagged(tag: string): { any }
		local found = {}
		for _, place in { space, storage } do
			for _, thing in place:GetDescendants() do
				if thing:HasTag(tag) then
					table.insert(found, thing)
				end
			end
		end
		return found
	end
	services.CollectionService = {
		GetTagged = function(_, tag)
			return world.tagged(tag)
		end,
		GetInstanceAddedSignal = signal,
		GetInstanceRemovedSignal = function(_, tag)
			local removed = signal()
			instances.untagged:Connect(function(thing, lost)
				if lost == tag then
					removed.fire(thing)
				end
			end)
			return removed
		end,
	}
	local shared: { [string]: any } = {
		game = setmetatable({
			JobId = world.job,
			BindToClose = function(_, callback: () -> ())
				table.insert(closing, callback)
			end,
			GetService = function(_, name: string)
				return assert(services[name], `no fake {name}`)
			end,
		}, {
			__index = function(_, name)
				return if name == "PlaceId" then world.places.lobby else nil
			end,
		}),
		workspace = space,
		Instance = {
			new = function(class: string, ...: any)
				if class == "DataStoreOptions" then
					return { SetExperimentalFeatures = function() end }
				end
				return instances.new(class, ...)
			end,
		},
		script = { Name = "server" },
		task = fakeTask,
		os = setmetatable({
			clock = function()
				return world.now
			end,
			time = function()
				return math.floor(Server.EPOCH + world.now)
			end,
		}, { __index = os }),
		print = function(text: string)
			table.insert(world.lines, text)
		end,
		warn = function(text: string)
			world.warned = text
		end,
		CFrame = roblox.CFrame,
		Color3 = roblox.Color3,
		Vector2 = roblox.Vector2,
		Vector3 = roblox.Vector3,
		Enum = roblox.Enum,
		Region3 = roblox.Region3,
		RaycastParams = {
			new = function()
				return {
					AddToFilter = function(self: any, thing: any)
						self.FilterDescendantsInstances = table.clone(self.FilterDescendantsInstances)
						table.insert(self.FilterDescendantsInstances, thing)
					end,
				}
			end,
		},
		OverlapParams = {
			new = function()
				return {}
			end,
		},
		TweenInfo = { new = function() end },
		PhysicalProperties = roblox.PhysicalProperties,
		Random = {
			new = function()
				return {
					NextNumber = function(_, low: number?, high: number?)
						local share = if world.dice then world.dice() else world.roll or 0.5
						return (low or 0) + share * ((high or 1) - (low or 0))
					end,
					NextUnitVector = function()
						return world.unit or roblox.Vector3.new(0, 1, 0)
					end,
				}
			end,
		},
	}
	local run: (file: string, own: string) -> any
	-- The real one. What it has open can be looked at in `saved`, as always.
	local function realStore(): any
		local real = run("vendor/ProfileStore.luau", "ProfileStore")
		local new = real.New
		real.New = function(name: string, template: any)
			local store = new(name, template)
			local start = store.StartSessionAsync
			store.StartSessionAsync = function(self: any, key: string, options: any)
				local profile = start(self, key, options)
				if profile then
					world.saved[key] = profile.Data
				end
				return profile
			end
			return store
		end
		return real
	end
	-- `own` is the module that requires, for "@self/x"; "./x" is next to it.
	local function requireFrom(own: string): (any) -> any
		local folder = string.match(own, "^(.*/)[^/]+$") or ""
		return function(what: any)
			if type(what) == "string" then
				local inside = string.match(what, "^@self/(.+)$")
				if inside and own == "" then
					if world.stubs[inside] == nil then
						world.stubs[inside] = run(`src/{world.place}/server/{inside}.luau`, inside)
					end
					return world.stubs[inside]
				end
				if inside then
					return load(`{own}/{inside}`)
				end
				if own == "Punch" then
					return harness.shared(`Guns/{string.sub(what, 3)}`)
				end
				local above = string.match(what, "^%.%./(.+)$")
				return load(above or folder .. string.match(what, "^%./(.+)$") :: string)
			elseif string.match(what.path, "^/Common/") then
				return load(string.match(what.path, "^/Common/(.+)$") :: string)
			elseif what.path == "/Shared/Net" then
				return net
			elseif what.path == "/Shared/Models" then
				loaded.Models = loaded.Models or run("src/shared/Models.luau", "Models")
				return loaded.Models
			elseif what.path == "/Shared/Sight" then
				-- It looks around in this world.
				loaded.Sight = loaded.Sight or run("src/shared/Sight.luau", "Sight")
				return loaded.Sight
			elseif what.path == "/Shared/Map/Builder" then
				loaded.Builder = loaded.Builder or run("src/shared/Map/Builder.luau", "Builder")
				return loaded.Builder
			elseif what.path == "/Shared/Guns/Punch" then
				loaded.Punch = loaded.Punch or run("src/shared/Guns/Punch.luau", "Punch")
				return loaded.Punch
			elseif what.path == "/Vendor/ProfileStore" then
				if shares.cloud and loaded.ProfileStore == nil then
					loaded.ProfileStore = realStore()
				end
				return loaded.ProfileStore or profileStore
			end
			return harness.shared(string.match(what.path, "^/Shared/(.+)$") :: string)
		end
	end
	local base = getfenv()
	function run(file: string, own: string): any
		local environment = table.clone(shared)
		environment.require = requireFrom(own)
		setmetatable(environment, { __index = base })
		return luau.load(fs.readFile(file), { debugName = file, environment = environment :: any })()
	end
	function load(name: string): any
		if loaded[name] == nil then
			local file = `src/server/{name}.luau`
			local here = `src/{world.place}/server/{name}.luau`
			file = if fs.isFile(here) then here else file
			loaded[name] = run(if fs.isFile(file) then file else `src/server/{name}/init.luau`, name)
		end
		return loaded[name]
	end
	world.load = load
	-- Starts the raid server the way the game does, or the lobby's with "hideout".
	-- `stubs` stands in for modules that sit next to its start-up script.
	function world.boot(stubs: { [string]: any }, place: string?)
		world.stubs, world.place = stubs, place or "raid"
		run(`src/{world.place}/server/init.server.luau`, "")
	end

	-- With `at` they always spawn right there, wherever the raid wants them.
	-- `ticket` is the data their teleport brought along.
	function world.join(id: number, at: any?, ticket: any?): any
		local player: any =
			{ UserId = id, Parent = playersService, Name = `player{id}`, DisplayName = `Player{id}` }
		player.GetNetworkPing = function()
			return player.ping or 0
		end
		player.GetJoinData = function()
			return { TeleportData = ticket, ReferredByPlayerId = (world.referred or {})[id] }
		end
		local attributes: { [string]: any } = {}
		player.GetAttribute = function(_, name: string)
			return attributes[name]
		end
		player.SetAttribute = function(_, name: string, value: any)
			attributes[name] = value
		end
		player.RequestStreamAroundAsync = function() end
		player.IsFriendsWithAsync = function(_, other: number)
			return world.friends ~= nil and world.friends[`{id} {other}`] == true
		end
		player.Kick = function(_, why)
			player.kicked = why
		end
		player.LoadCharacterWithHumanoidDescriptionAsync = function()
			if player.Character then
				player.Character:Destroy()
			end
			assert(not world.noBodies, "no body")
			player.Character = instances.fresh(space, at)
			if at then
				player.Character.PivotTo = function() end
			end
			player.humanoid = player.Character:FindFirstChildOfClass("Humanoid")
		end
		if world.stubs == nil then
			world.stand(player, at)
		end
		table.insert(world.players, player)
		playersService.PlayerAdded.fire(player)
		return player
	end
	-- A fresh body for this player.
	function world.stand(player: any, at: any)
		local middle = { Position = at, CFrame = roblox.CFrame.new(at) }
		local humanoid = { Health = 100, RootPart = middle }
		player.humanoid = humanoid
		player.Character = {
			attributes = {},
			FindFirstChildOfClass = function()
				return humanoid
			end,
			FindFirstChild = function()
				return middle
			end,
			SetAttribute = function(self: any, name, value)
				self.attributes[name] = value
			end,
			GetAttribute = function(self: any, name)
				return self.attributes[name]
			end,
		}
	end
	-- What a client could know: everything it was sent, by name.
	function world.told(player: any, name: string): { any }
		local found = {}
		for _, message in world.sent do
			if message.to == player and message.name == name then
				table.insert(found, message.args)
			end
		end
		return found
	end
	function world.quit(player: any)
		if player.Parent == nil then
			return -- they are gone already
		end
		playersService.PlayerRemoving.fire(player)
		if player.Character and player.Character.Destroy then
			player.Character:Destroy()
		end
		table.remove(world.players, table.find(world.players, player))
		player.Parent = nil
	end
	return world
end

return Server
