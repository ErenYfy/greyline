--!strict
-- A pretend player's computer: runs the real client files on instances that know
-- Roblox's own classes, so a wrong property or a wrong kind of value is an error
-- here too. Nothing is drawn; `drawn` tells what would be on the screen.
local fs = require("@lune/fs")
local harness = require("./harness")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")

local machine = {}

local database = roblox.getReflectionDatabase()
local EPOCH = 1_800_000_000
local NO_KEY = { Name = "Unknown" } -- of a mouse button

type Class = { chain: { [string]: boolean }, kinds: { [string]: string }, defaults: { [string]: any } }
local classes: { [string]: Class } = {}

local function class(name: string): Class
	local known = classes[name]
	if known then
		return known
	end
	local own = assert(database:GetClass(name), `no class {name}`) :: any
	local made: Class = { chain = { [name] = true }, kinds = {}, defaults = {} }
	if own.Superclass then
		local above = class(own.Superclass)
		made.chain = table.clone(above.chain)
		made.chain[name] = true
		made.kinds, made.defaults = table.clone(above.kinds), table.clone(above.defaults)
	end
	for property, about in own.Properties do
		made.kinds[property] = about.Datatype
	end
	for property, value in own.DefaultProperties do
		made.defaults[property] = value
	end
	classes[name] = made
	return made
end

-- What a property of that kind takes, by `typeof`.
local TAKES: { [string]: string } = {
	Bool = "boolean",
	Float32 = "number",
	Float64 = "number",
	Int32 = "number",
	Int64 = "number",
	String = "string",
	ContentId = "string",
	Ref = "Instance",
	Color3uint8 = "Color3",
	OptionalCFrame = "CFrame",
}
local EVENTS = {
	"Activated",
	"AncestryChanged",
	"ChildAdded",
	"ChildRemoved",
	"CharacterAdded",
	"CharacterRemoving",
	"DescendantAdded",
	"DescendantRemoving",
	"Destroying",
	"Died",
	"Ended",
	"FocusLost",
	"Focused",
	"Heartbeat",
	"InputBegan",
	"InputChanged",
	"InputEnded",
	"LastInputTypeChanged",
	"Loaded",
	"MouseEnter",
	"MouseLeave",
	"OnClientEvent",
	"OnTeleport",
	"PlayerAdded",
	"PlayerRemoving",
	"PreSimulation",
	"RenderStepped",
	"Stepped",
	"StateChanged",
	"TouchEnabledChanged",
	"WindowFocusReleased",
	"TextBoxFocusReleased",
	"GamepadDisconnected",
	"WindowFocused",
	"Seated",
	"Jumping",
	"Running",
	"FreeFalling",
	"Touched",
	"Completed",
	"JumpRequest",
	"PreRender",
	"PostSimulation",
	"PreAnimation",
	"AttributeChanged",
}
-- Values Roblox works out by itself or that have no default in the list.
local WITHOUT: { [string]: any } = {
	Position = roblox.Vector3.zero,
	CFrame = roblox.CFrame.new(),
	Size = roblox.Vector3.one,
	C0 = roblox.CFrame.new(),
	C1 = roblox.CFrame.new(),
	AssemblyLinearVelocity = roblox.Vector3.zero,
	AssemblyAngularVelocity = roblox.Vector3.zero,
	TimeLength = 1,
	TimePosition = 0,
	IsPlaying = false,
	IsLoaded = true,
	WorldPosition = roblox.Vector3.zero,
}

-- `world` is the server it is on (tests/server), or nil for a machine alone.
-- `me` is the player there.
function machine.new(options: {
	width: number,
	height: number,
	world: any,
	me: any,
	models: (boolean | (name: string, make: any) -> any)?,
}): any
	local self: any = {
		width = options.width,
		height = options.height,
		now = if options.world then options.world.now else 100,
		sent = {}, -- what it told the server
		lag = nil :: number?, -- seconds a message takes, each way; set world.copies with it
		line = nil :: any, -- or a bad connection (tests/line), for the body's attributes as well
		onBody = nil :: ((there: boolean) -> ())?, -- the server gave them another body, or none
		rides = nil :: boolean?, -- another machine moves the world they share
		warned = {},
		connections = 0,
		alive = 0, -- instances that weren't destroyed
		mouse = roblox.Vector2.new(-100, -100),
		keys = {} :: { [any]: boolean },
		last = roblox.Enum.UserInputType.MouseMovement,
		core = {} :: { [any]: boolean },
	}
	local world, me = options.world, options.me
	local tasks: { { at: number, thread: thread } } = {}

	local function resume(thread: thread, ...: any)
		local ok, problem = coroutine.resume(thread, ...)
		if not ok then
			error(`{problem}\n{debug.traceback(thread)}`, 0)
		end
	end

	local function signal(): any
		local event = { listeners = {} :: { any } }
		local function connect(listener: any, once: boolean): any
			local entry: any = { call = listener, once = once, Connected = true }
			table.insert(event.listeners, entry)
			self.connections += 1
			entry.Disconnect = function()
				if entry.Connected then
					entry.Connected = false
					self.connections -= 1
					table.remove(event.listeners, table.find(event.listeners, entry) :: number)
				end
			end
			return entry
		end
		function event.Connect(_, listener)
			return connect(listener, false)
		end
		function event.Once(_, listener)
			return connect(listener, true)
		end
		function event.Wait()
			local thread = coroutine.running()
			connect(function(...)
				resume(thread, ...)
			end, true)
			return coroutine.yield()
		end
		function event.fire(...)
			for _, entry in table.clone(event.listeners) do
				if entry.Connected then
					if entry.once then
						entry.Disconnect()
					end
					resume(coroutine.create(entry.call), ...)
				end
			end
		end
		return event
	end

	local MOCK = {} -- marks instances
	local tagged: { [string]: { added: any, removed: any } } = {}
	local tree: any
	local new: (string) -> any

	local function kindOf(value: any): string
		return if type(value) == "table" and rawget(value, MOCK) then "Instance" else typeof(value)
	end

	local function tag(name: string): any
		tagged[name] = tagged[name] or { added = signal(), removed = signal() }
		return tagged[name]
	end

	local function within(thing: any): boolean
		while thing do
			if thing == tree then
				return true
			end
			thing = thing.Parent
		end
		return false
	end

	local methods: { [string]: any } = {}
	local derived: { [string]: (any) -> any } = {}

	-- How big a box is on the screen, in pixels.
	local function size(thing: any): any
		if thing:IsA("LayerCollector") then
			return roblox.Vector2.new(self.width, self.height)
		end
		local above = if thing.Parent and thing.Parent:IsA("GuiBase2d") then size(thing.Parent) else nil
		local s = thing.Size
		above = above or roblox.Vector2.zero
		return roblox.Vector2.new(above.X * s.X.Scale + s.X.Offset, above.Y * s.Y.Scale + s.Y.Offset)
	end
	local function corner(thing: any): any
		if thing:IsA("LayerCollector") or not (thing.Parent and thing.Parent:IsA("GuiBase2d")) then
			return roblox.Vector2.zero
		end
		local above, s, p = size(thing.Parent), size(thing), thing.Position
		return corner(thing.Parent)
			+ roblox.Vector2.new(
				above.X * p.X.Scale + p.X.Offset - s.X * thing.AnchorPoint.X,
				above.Y * p.Y.Scale + p.Y.Offset - s.Y * thing.AnchorPoint.Y
			)
	end
	derived.AbsoluteSize, derived.AbsolutePosition = size, corner
	function derived.ViewportSize()
		return roblox.Vector2.new(self.width, self.height)
	end
	function derived.WorldCFrame(thing)
		return thing.Parent.CFrame * thing.CFrame
	end
	function derived.WorldPosition(thing)
		return thing.Parent:IsA("BasePart") and (thing.Parent.CFrame * thing.CFrame).Position
			or thing.Position
	end

	local function copy(thing: any): any
		if not thing.Archivable then
			return nil
		end
		local inner = rawget(thing, MOCK)
		local made = new(thing.ClassName)
		local mine = rawget(made, MOCK)
		mine.values = table.clone(inner.values)
		mine.values.Parent = nil
		mine.attributes = table.clone(inner.attributes)
		mine.tags = table.clone(inner.tags)
		for _, child in inner.children do
			local clone = copy(child)
			if clone then
				clone.Parent = made
			end
		end
		return made
	end

	-- A copy points at its own pieces where the first one pointed at its own.
	local function clone(thing: any): any
		local made = copy(thing)
		if made == nil then
			return nil
		end
		local map = {}
		local function walk(from: any, to: any)
			map[from] = to
			local children = rawget(to, MOCK).children
			local at = 0
			for _, child in rawget(from, MOCK).children do
				if child.Archivable then
					at += 1
					walk(child, children[at])
				end
			end
		end
		walk(thing, made)
		for _, to in map do
			for key, value in rawget(to, MOCK).values do
				if key ~= "Parent" and map[value] then
					rawget(to, MOCK).values[key] = map[value]
				end
			end
		end
		return made
	end

	methods.Clone = clone
	function methods.IsA(thing, name)
		return class(thing.ClassName).chain[name] == true
	end
	function methods.GetChildren(thing)
		return table.clone(rawget(thing, MOCK).children)
	end
	function methods.GetDescendants(thing)
		local all = {}
		local function walk(from: any)
			for _, child in rawget(from, MOCK).children do
				table.insert(all, child)
				walk(child)
			end
		end
		walk(thing)
		return all
	end
	local function seek(thing: any, test: (any) -> boolean, deep: boolean?): any
		for _, child in rawget(thing, MOCK).children do
			if test(child) then
				return child
			end
			local found = if deep then seek(child, test, true) else nil
			if found then
				return found
			end
		end
		return nil
	end
	function methods.FindFirstChild(thing, name, deep)
		assert(type(name) == "string", "FindFirstChild needs a name")
		return seek(thing, function(child)
			return child.Name == name
		end, deep)
	end
	function methods.FindFirstChildOfClass(thing, name)
		return seek(thing, function(child)
			return child.ClassName == name
		end)
	end
	function methods.FindFirstChildWhichIsA(thing, name, deep)
		return seek(thing, function(child)
			return child:IsA(name)
		end, deep)
	end
	local function above(thing: any, test: (any) -> boolean): any
		local up = thing.Parent
		while up and not test(up) do
			up = up.Parent
		end
		return up
	end
	function methods.FindFirstAncestor(thing, name)
		return above(thing, function(up)
			return up.Name == name
		end)
	end
	function methods.FindFirstAncestorOfClass(thing, name)
		return above(thing, function(up)
			return up.ClassName == name
		end)
	end
	function methods.FindFirstAncestorWhichIsA(thing, name)
		return above(thing, function(up)
			return up:IsA(name)
		end)
	end
	function methods.WaitForChild(thing, name)
		while thing:FindFirstChild(name) == nil do
			self.task.wait(0.1)
		end
		return thing:FindFirstChild(name)
	end
	function methods.IsDescendantOf(thing, other)
		return above(thing, function(up)
			return up == other
		end) ~= nil
	end
	function methods.IsAncestorOf(thing, other)
		return other:IsDescendantOf(thing)
	end
	function methods.GetFullName(thing)
		return if thing.Parent then `{thing.Parent:GetFullName()}.{thing.Name}` else thing.Name
	end
	function methods.SetAttribute(thing, name, value)
		assert(type(value) ~= "table" and type(value) ~= "function", `attribute {name}: {type(value)}`)
		local inner = rawget(thing, MOCK)
		if inner.attributes[name] ~= value then
			inner.attributes[name] = value
			if inner.watched[name] then
				inner.watched[name].fire()
			end
			if inner.events.AttributeChanged then
				inner.events.AttributeChanged.fire(name)
			end
		end
	end
	function methods.GetAttribute(thing, name)
		assert(type(name) == "string", "GetAttribute needs a name")
		return rawget(thing, MOCK).attributes[name]
	end
	function methods.GetAttributes(thing)
		return table.clone(rawget(thing, MOCK).attributes)
	end
	function methods.GetAttributeChangedSignal(thing, name)
		local inner = rawget(thing, MOCK)
		inner.watched[name] = inner.watched[name] or signal()
		return inner.watched[name]
	end
	function methods.GetPropertyChangedSignal(thing, name)
		local inner = rawget(thing, MOCK)
		inner.changed[name] = inner.changed[name] or signal()
		return inner.changed[name]
	end
	function methods.AddTag(thing, name)
		local inner = rawget(thing, MOCK)
		if not inner.tags[name] then
			inner.tags[name] = true
			if within(thing) then
				tag(name).added.fire(thing)
			end
		end
	end
	function methods.RemoveTag(thing, name)
		local inner = rawget(thing, MOCK)
		if inner.tags[name] then
			inner.tags[name] = nil
			if within(thing) then
				tag(name).removed.fire(thing)
			end
		end
	end
	function methods.HasTag(thing, name)
		return rawget(thing, MOCK).tags[name] == true
	end
	function methods.GetTags(thing)
		local names = {}
		for name in rawget(thing, MOCK).tags do
			table.insert(names, name)
		end
		return names
	end
	function methods.ClearAllChildren(thing)
		for _, child in thing:GetChildren() do
			child:Destroy()
		end
	end
	function methods.Destroy(thing)
		local inner = rawget(thing, MOCK)
		if inner.gone then
			return
		end
		if inner.events.Destroying then
			inner.events.Destroying.fire()
		end
		thing.Parent = nil
		inner.gone = true
		self.alive -= 1
		for _, child in thing:GetChildren() do
			child:Destroy()
		end
		for _, set in { inner.events, inner.watched, inner.changed } do
			for _, event in set do
				for _, entry in table.clone(event.listeners) do
					entry.Disconnect()
				end
			end
		end
	end
	function methods.GetPivot(thing)
		if thing:IsA("BasePart") then
			return thing.CFrame * thing.PivotOffset
		end
		local main = thing.PrimaryPart or thing:FindFirstChildWhichIsA("BasePart", true)
		return rawget(thing, MOCK).pivot or (if main then main.CFrame else roblox.CFrame.new())
	end
	function methods.PivotTo(thing, to)
		local from = thing:GetPivot()
		if thing:IsA("BasePart") then
			thing.CFrame = to * thing.PivotOffset:Inverse()
			return
		end
		for _, part in thing:GetDescendants() do
			if part:IsA("BasePart") then
				part.CFrame = to * from:ToObjectSpace(part.CFrame)
			end
		end
		rawget(thing, MOCK).pivot = to
	end
	function methods.GetScale(thing)
		return rawget(thing, MOCK).scale or 1
	end
	function methods.ScaleTo(thing, to)
		assert(to > 0 and to == to, `{thing.Name} scaled to {to}`)
		local by, pivot = to / thing:GetScale(), thing:GetPivot()
		rawget(thing, MOCK).scale = to
		for _, part in thing:GetDescendants() do
			if part:IsA("BasePart") then
				local at = pivot:ToObjectSpace(part.CFrame)
				part.Size *= by
				part.CFrame = pivot * (at + at.Position * (by - 1))
			end
		end
	end
	function methods.GetBoundingBox(thing)
		local low, high = roblox.Vector3.one * 1e5, roblox.Vector3.one * -1e5
		local pivot = thing:GetPivot()
		for _, part in thing:GetDescendants() do
			if part:IsA("BasePart") then
				local at = pivot:PointToObjectSpace(part.Position)
				low, high = low:Min(at - part.Size / 2), high:Max(at + part.Size / 2)
			end
		end
		if low.X > high.X then
			return pivot, roblox.Vector3.zero
		end
		return pivot * roblox.CFrame.new((low + high) / 2), high - low
	end
	function methods.GetExtentsSize(thing)
		local _, extents = thing:GetBoundingBox()
		return extents
	end
	-- Sounds, tracks and tweens.
	for _, name in
		{ "Play", "Stop", "Pause", "Resume", "Cancel", "Emit", "Clear", "AdjustSpeed", "AdjustWeight" }
	do
		methods[name] = function() end
	end
	function methods.CaptureFocus(thing)
		self.typing = thing
	end
	function methods.ReleaseFocus(thing)
		if self.typing == thing then
			self.typing = nil
			thing.FocusLost.fire(false)
		end
	end
	function methods.WorldToViewportPoint(camera, at)
		local p = camera.CFrame:PointToObjectSpace(at)
		local half = math.tan(math.rad(camera.FieldOfView) / 2) * math.max(0.01, -p.Z)
		local x = self.width / 2 + p.X / half * self.height / 2
		local y = self.height / 2 - p.Y / half * self.height / 2
		local on = p.Z < 0 and x >= 0 and y >= 0 and x <= self.width and y <= self.height
		return roblox.Vector3.new(x, y, -p.Z), on
	end
	function methods.ViewportPointToRay(camera, x, y)
		local half = math.tan(math.rad(camera.FieldOfView) / 2)
		local way = roblox.Vector3.new(
			(x - self.width / 2) / (self.height / 2) * half,
			-(y - self.height / 2) / (self.height / 2) * half,
			-1
		)
		return { Origin = camera.CFrame.Position, Direction = camera.CFrame:VectorToWorldSpace(way.Unit) }
	end
	function methods.Raycast()
		return nil
	end
	function methods.SetTextureOffset() end
	function methods.GetPartBoundsInRadius()
		return {}
	end
	methods.GetPartBoundsInBox = methods.GetPartBoundsInRadius
	function methods.BulkMoveTo(_, parts, frames)
		assert(#parts == #frames, "as many places as parts")
		for i, part in parts do
			part.CFrame = frames[i]
		end
	end
	function methods.GetServerTimeNow()
		return EPOCH + self.now
	end
	function methods.GetState()
		return roblox.Enum.HumanoidStateType.Running
	end
	function methods.SetStateEnabled() end
	function methods.LoadAnimation()
		return new("AnimationTrack")
	end

	local META = {}
	function META.__index(thing: any, key: any): any
		local inner = rawget(thing, MOCK)
		local value = inner.values[key]
		if value ~= nil then
			return value
		elseif key == "ClassName" then
			return inner.class
		elseif derived[key] and not (key == "WorldPosition" and thing.Parent == nil) then
			return derived[key](thing)
		elseif table.find(EVENTS, key) then
			inner.events[key] = inner.events[key] or signal()
			return inner.events[key]
		elseif methods[key] then
			return methods[key]
		end
		local known = class(inner.class)
		if known.defaults[key] ~= nil then
			return known.defaults[key]
		elseif known.kinds[key] then
			local kind = known.kinds[key]
			local without = WITHOUT[key]
			if without ~= nil and typeof(without) == (TAKES[kind] or kind) then
				return without
			end
			return if kind == "Ref"
				then nil
				elseif kind == "Bool" then false
				elseif TAKES[kind] == "number" then 0
				elseif TAKES[kind] == "string" then ""
				else nil
		end
		local child = thing:FindFirstChild(key)
		return child or error(`{key} is not a valid member of {inner.class} {inner.values.Name}`, 2)
	end
	function META.__newindex(thing: any, key: any, value: any)
		local inner = rawget(thing, MOCK)
		if key == "Parent" then
			local old = inner.values.Parent
			if old == value then
				return
			end
			assert(not (inner.gone and value), `{inner.values.Name} was destroyed and gets a parent`)
			assert(value == nil or kindOf(value) == "Instance", `a parent can't be a {kindOf(value)}`)
			local was = within(thing)
			if old then
				local children = rawget(old, MOCK).children
				table.remove(children, table.find(children, thing) :: number)
			end
			inner.values.Parent = value
			if value then
				table.insert(rawget(value, MOCK).children, thing)
			end
			local is = within(thing)
			if was ~= is then
				local all = methods.GetDescendants(thing)
				table.insert(all, 1, thing)
				for _, each in all do
					for name in table.clone(rawget(each, MOCK).tags) do
						tag(name)[if is then "added" else "removed"].fire(each)
					end
				end
			end
			local up = value
			while up do
				local events = rawget(up, MOCK).events
				if events.DescendantAdded then
					events.DescendantAdded.fire(thing)
					for _, each in methods.GetDescendants(thing) do
						events.DescendantAdded.fire(each)
					end
				end
				if up == value and events.ChildAdded then
					events.ChildAdded.fire(thing)
				end
				up = rawget(up, MOCK).values.Parent
			end
			return
		end
		local known = class(inner.class)
		local kind = known.kinds[key]
		if kind == nil then
			error(`{key} is not a valid member of {inner.class} {inner.values.Name}`, 2)
		end
		local wanted = if string.sub(kind, 1, 5) == "Enum." then "EnumItem" else TAKES[kind] or kind
		local got = kindOf(value)
		if got ~= wanted and not (value == nil and kind == "Ref") then
			error(`{inner.class}.{key} takes a {wanted}, not a {got}`, 2)
		end
		if wanted == "number" and value ~= value then
			error(`{inner.class}.{key} is nan`, 2)
		end
		if string.sub(kind, 1, 5) == "Enum." and `Enum.{value.EnumType}` ~= `{kind}` then
			local name = string.match(tostring(value), "Enum%.(%w+)%.")
			if name and `Enum.{name}` ~= kind then
				error(`{inner.class}.{key} takes {kind}, not {value}`, 2)
			end
		end
		if inner.values[key] == value then
			return
		end
		inner.values[key] = value
		if key == "CFrame" and known.chain.BasePart then
			inner.values.Position = value.Position
		elseif key == "Position" and known.chain.BasePart then
			inner.values.CFrame = roblox.CFrame.new(value) * thing.CFrame.Rotation
		end
		if inner.changed[key] then
			inner.changed[key].fire()
		end
	end
	function META.__tostring(thing: any): string
		return rawget(thing, MOCK).values.Name
	end

	function new(name: string): any
		class(name)
		self.alive += 1
		return setmetatable({
			[MOCK] = {
				class = name,
				values = { Name = name },
				attributes = {},
				tags = {},
				children = {},
				events = {},
				watched = {},
				changed = {},
			},
		}, META)
	end
	self.make = function(name: string, called: string?, parent: any?): any
		local thing = new(name)
		thing.Name = called or name
		thing.Parent = parent
		return thing
	end

	-- A real model from the game's own files.
	local COPIED = { "Name", "Size", "CFrame", "Transparency", "Color", "PivotOffset", "C0", "C1" }
	local function real(source: any): any
		local made = new(source.ClassName)
		for _, property in COPIED do
			local ok, value = pcall(function()
				return source[property]
			end)
			if ok and value ~= nil then
				made[property] = value
			end
		end
		for key, value in source:GetAttributes() do
			made:SetAttribute(key, value)
		end
		for _, child in source:GetChildren() do
			real(child).Parent = made
		end
		return made
	end

	tree = new("DataModel")
	self.game = tree
	-- Gives something functions that the real one has and this one doesn't.
	function self.methods(thing: any, list: { [string]: any })
		for name, method in list do
			rawget(thing, MOCK).values[name] = method
		end
	end
	local services: { [string]: any } = {}
	local function service(name: string): any
		if services[name] == nil then
			services[name] = new(name)
			services[name].Parent = tree
		end
		return services[name]
	end
	self.service = service
	local space = service("Workspace")
	local camera = self.make("Camera", "Camera", space)
	camera.CFrame, camera.FieldOfView = roblox.CFrame.new(0, 10, 0), 70
	space.CurrentCamera = camera
	self.make("Terrain", "Terrain", space)
	self.workspace, self.camera = space, camera

	local players = service("Players")
	local player = self.make("Player", if me then me.Name else "player1", players)
	player.UserId = if me then me.UserId else 1
	player.DisplayName = if me then me.DisplayName else "Player1"
	self.make("PlayerGui", "PlayerGui", player)
	players.LocalPlayer = player
	self.player = player

	local fakes: { [string]: { [string]: any } } = {
		Players = {
			GetPlayers = function()
				local list = {}
				for _, each in players:GetChildren() do
					if each:IsA("Player") then
						table.insert(list, each)
					end
				end
				return list
			end,
			GetPlayerByUserId = function(_, id)
				for _, each in players:GetChildren() do
					if each.UserId == id then
						return each
					end
				end
				return nil
			end,
			GetPlayerFromCharacter = function(_, character)
				for _, each in players:GetChildren() do
					if each.Character == character then
						return each
					end
				end
				return nil
			end,
		},
		RunService = {
			IsServer = function()
				return false
			end,
			IsClient = function()
				return true
			end,
			IsStudio = function()
				return false
			end,
			BindToRenderStep = function(_, name, priority, act)
				table.insert(self.bound, { name = name, priority = priority, act = act })
				table.sort(self.bound, function(a: any, b: any)
					return a.priority < b.priority
				end)
			end,
			UnbindFromRenderStep = function(_, name)
				for i = #self.bound, 1, -1 do
					if self.bound[i].name == name then
						table.remove(self.bound, i)
					end
				end
			end,
		},
		UserInputService = {
			GetMouseLocation = function()
				return self.mouse
			end,
			GetMouseDelta = function()
				return self.delta or roblox.Vector2.zero
			end,
			GetLastInputType = function()
				return self.last
			end,
			GetStringForKeyCode = function(_, key)
				return self.printed and self.printed[key.Name] or ""
			end,
			GetFocusedTextBox = function()
				return self.typing
			end,
			IsKeyDown = function(_, key)
				return self.keys[key] == true
			end,
			IsMouseButtonPressed = function(_, button)
				return self.keys[button] == true
			end,
			IsGamepadButtonDown = function(_, _, key)
				return self.keys[key] == true
			end,
			GetGamepadState = function()
				return self.sticks or {}
			end,
			GetConnectedGamepads = function()
				return {}
			end,
		},
		ContextActionService = {
			BindActionAtPriority = function(_, name, act, _, _, ...)
				if name ~= "Look" then -- client/Stick reads the stick by itself
					self.pad = { name = name, act = act, keys = { ... } }
				end
			end,
			UnbindAction = function(_, name)
				if self.pad and self.pad.name == name then
					self.pad = nil
				end
			end,
		},
		CollectionService = {
			GetTagged = function(_, name)
				local list = {}
				for _, thing in tree:GetDescendants() do
					if rawget(thing, MOCK).tags[name] then
						table.insert(list, thing)
					end
				end
				return list
			end,
			GetInstanceAddedSignal = function(_, name)
				return tag(name).added
			end,
			GetInstanceRemovedSignal = function(_, name)
				return tag(name).removed
			end,
			HasTag = function(_, thing, name)
				return thing:HasTag(name)
			end,
			AddTag = function(_, thing, name)
				thing:AddTag(name)
			end,
		},
		ContentProvider = {
			PreloadAsync = function(_, list, told)
				local thread = coroutine.running()
				table.insert(tasks, { at = self.now + 0.4, thread = thread })
				coroutine.yield()
				for _ = 1, if told then #list else 0 do
					told("", roblox.Enum.AssetFetchStatus.Success)
				end
			end,
		},
		StarterGui = {
			SetCoreGuiEnabled = function(_, kind, on)
				self.core[kind] = on
			end,
			SetCore = function() end,
		},
		TweenService = {
			Create = function(_, thing, _, goal)
				return {
					Completed = signal(),
					Play = function()
						for key, value in goal do
							thing[key] = value
						end
					end,
					Cancel = function() end,
				}
			end,
		},
		Debris = {
			AddItem = function(_, thing, seconds)
				self.task.delay(seconds or 10, function()
					thing:Destroy()
				end)
			end,
		},
		TeleportService = { SetTeleportGui = function() end },
		HttpService = {
			JSONEncode = function()
				return ""
			end,
			GenerateGUID = function()
				self.guids = (self.guids or 0) + 1
				return `guid{self.guids}`
			end,
		},
	}
	self.bound = {}
	for name, own in fakes do
		local inner = service(name)
		for key, value in own do
			rawget(inner, MOCK).values[key] = value
		end
	end
	rawget(tree, MOCK).values.IsLoaded = function()
		return true
	end
	rawget(tree, MOCK).values.GetService = function(_, name: string)
		return service(name)
	end
	service("Lighting")
	service("UserInputService").MouseBehavior = roblox.Enum.MouseBehavior.Default

	-- `ReplicatedStorage.Shared.Guns` turns into the path "src/shared/Guns".
	local storage = service("ReplicatedStorage")
	self.storage = storage
	local function path(at: string): any
		return setmetatable({ path = at }, {
			__index = function(_, name)
				return path(`{at}/{name}`)
			end,
		})
	end
	local held = rawget(storage, MOCK).values
	held.Shared, held.Client = path("src/shared"), path("src/client")
	local first = self.make("Folder", "First", service("ReplicatedFirst"))
	rawget(first, MOCK).values.Screen = path("src/first/Screen")
	local remotes = self.make("Folder", "Remotes", storage)
	self.remotes = remotes

	-- Models come a moment after they were asked for, as from the real server.
	local library = if options.models then self.make("Folder", "Assets", storage) else nil
	local carried: { { at: number, names: { string } } } = {}
	local function deliver(names: { string })
		local missing = {}
		for _, name in names do
			local file = `assets/{name}.rbxm`
			local way = string.split(name, "/")
			local own = if type(options.models) == "function"
				then (options.models :: any)(name, self.make)
				else nil
			if library == nil or not own and not fs.isFile(file) then
				table.insert(missing, name)
				continue
			end
			local shelf = library:FindFirstChild(way[1]) or self.make("Folder", way[1], library)
			if shelf:FindFirstChild(way[2]) == nil then
				local model = own or real(roblox.deserializeModel(fs.readFile(file))[1])
				model.Name = way[2]
				model.Parent = shelf
			end
		end
		if #missing > 0 then
			remotes.Models.OnClientEvent.fire(missing)
		end
	end

	local function away(value: any): any
		if type(value) ~= "table" or value.IsA or getmetatable(value) then
			return value
		end
		local made = {}
		for key, inner in value do
			made[key] = away(inner)
		end
		return made
	end

	local function remote(name: string)
		local event = self.make("RemoteEvent", name, remotes)
		rawget(event, MOCK).values.FireServer = function(_, ...)
			local args = away({ ... })
			table.insert(self.sent, { name = name, args = args, at = self.now })
			if name == "Models" then
				table.insert(carried, { at = self.now + 0.3, names = args[1] })
			elseif world and self.line then
				local count = select("#", ...)
				self.line:send("up", world.now, function()
					world.ask(me, name, table.unpack(args, 1, count))
				end)
			elseif world and self.online ~= false and self.lag then
				local count = select("#", ...)
				self.task.delay(self.lag, function()
					world.ask(me, name, table.unpack(args, 1, count))
				end)
			elseif world and self.online ~= false then
				world.ask(me, name, table.unpack(args, 1, select("#", ...)))
			end
		end
	end

	self.task = {
		spawn = function(f: any, ...: any)
			local thread = if type(f) == "thread" then f else coroutine.create(f)
			resume(thread, ...)
			return thread
		end,
		defer = function(f: any)
			table.insert(tasks, { at = self.now, thread = coroutine.create(f) })
		end,
		wait = function(seconds: number?)
			table.insert(tasks, { at = self.now + (seconds or 0), thread = coroutine.running() })
			return coroutine.yield()
		end,
		delay = function(seconds: number, f: any, ...: any)
			local sent = table.pack(...)
			local thread = coroutine.create(function()
				return f(table.unpack(sent, 1, sent.n))
			end)
			table.insert(tasks, { at = self.now + seconds, thread = thread })
			return thread
		end,
		cancel = function(thread: thread)
			for i = #tasks, 1, -1 do
				if tasks[i].thread == thread then
					table.remove(tasks, i)
				end
			end
		end,
	}

	local shared: { [string]: any } = {
		game = tree,
		workspace = space,
		task = self.task,
		Instance = {
			new = function(name: string, parent: any?)
				local thing = new(name)
				if parent then
					thing.Parent = parent
				end
				return thing
			end,
		},
		typeof = kindOf,
		os = setmetatable({
			clock = function()
				return self.now
			end,
			time = function()
				return math.floor(EPOCH + self.now)
			end,
		}, { __index = os }),
		time = function()
			return self.now
		end,
		tick = function()
			return EPOCH + self.now
		end,
		warn = function(...)
			table.insert(self.warned, table.concat({ ... }, " "))
		end,
		RaycastParams = {
			new = function()
				return { FilterDescendantsInstances = {}, AddToFilter = function() end }
			end,
		},
		OverlapParams = {
			new = function()
				return {}
			end,
		},
		TweenInfo = {
			new = function(...)
				return { ... }
			end,
		},
		Random = {
			new = function()
				return {
					NextNumber = function(_, low: number?, high: number?)
						return (low or 0) + math.random() * ((high or 1) - (low or 0))
					end,
					NextInteger = function(_, low: number, high: number)
						return math.random(low, high)
					end,
					NextUnitVector = function()
						return roblox.Vector3.yAxis
					end,
				}
			end,
		},
	}
	for name, value in roblox :: any do
		if shared[name] == nil and type(value) == "table" then
			shared[name] = value
		end
	end
	shared.Enum = roblox.Enum

	local loaded: { [string]: any } = {}
	local function load(base: string): any
		if loaded[base] ~= nil then
			return loaded[base]
		end
		local file = `{base}.luau`
		local folder = string.match(base, "^(.*)/[^/]+$") :: string
		if not fs.isFile(file) then
			file = `{base}/init.luau`
		end
		assert(fs.isFile(file), `no module at {base}`)
		local environment: any = table.clone(shared)
		-- The loading screen asks for its files the old way.
		environment.script = {
			Parent = {
				WaitForChild = function(_, name: string)
					return path(`{folder}/{name}`)
				end,
			},
		}
		environment.require = function(what: any)
			if type(what) == "table" then
				return load(what.path)
			end
			local inside = string.match(what, "^@self/(.+)$")
			if inside then
				return load(`{base}/{inside}`)
			end
			local at = string.split(folder, "/")
			for _, piece in string.split(what, "/") do
				if piece == ".." then
					table.remove(at)
				elseif piece ~= "." then
					table.insert(at, piece)
				end
			end
			return load(table.concat(at, "/"))
		end
		setmetatable(environment, { __index = getfenv() })
		if file == "src/shared/Features.luau" then
			loaded[base] = harness.shared("Features") -- one switch for everybody
			return loaded[base]
		end
		local chunk = luau.load(fs.readFile(file), { debugName = file, environment = environment :: any })
		local result = chunk()
		loaded[base] = if result == nil then false else result
		return loaded[base]
	end
	for name in string.gmatch(fs.readFile("src/shared/Net.luau"), '| "(%w+)"') do
		remote(name)
	end
	remote("GunFire")

	-- One of the client's own modules.
	function self.client(name: string): any
		return load(`src/client/{name}`)
	end
	function self.shared(name: string): any
		return load(`src/shared/{name}`)
	end

	-- Something the server says.
	function self.hear(name: string, ...: any)
		remotes[name].OnClientEvent.fire(...)
	end

	local heard = 0
	-- What the server writes on this player's body comes the same way as messages.
	local body: any, written = nil, {} :: { [string]: any }
	local function mirror()
		local real = me.Character
		if real ~= body then
			local first = body == nil
			body, written = real, {}
			if not first and self.onBody then
				self.line:send("down", world.now, function()
					self.onBody(real ~= nil)
				end)
			end
		end
		if real == nil then
			return
		end
		local function own(act: (model: any) -> ())
			self.line:send("down", world.now, function()
				if self.player.Character then
					act(self.player.Character)
				end
			end)
		end
		local now = table.clone(real:GetAttributes())
		local health = me.humanoid and me.humanoid.Health
		for name in written do
			if name ~= "@health" and now[name] == nil then
				written[name] = nil
				own(function(model)
					model:SetAttribute(name, nil)
				end)
			end
		end
		for name, value in now do
			if written[name] ~= value then
				written[name] = value
				own(function(model)
					model:SetAttribute(name, value)
				end)
			end
		end
		if written["@health"] ~= health then
			written["@health"] = health
			own(function(model)
				model:FindFirstChildOfClass("Humanoid").Health = health
			end)
		end
	end
	-- One frame, for the server too.
	function self.step(dt: number)
		if world and self.line then
			self.line:step("up", world.now)
		end
		if world then
			if not self.rides then
				world.pass(dt)
			end
			self.now = world.now
			while self.line and heard < #world.sent do
				heard += 1
				local message = world.sent[heard]
				if message.to == me then
					self.line:send("down", world.now, function()
						local args = {}
						local count = table.maxn(message.args)
						for i = 1, count do
							local value = message.args[i]
							-- Their own body is another one here; the others' are too far away to be there.
							if value ~= nil and value == me.Character then
								args[i] = self.player.Character
							elseif type(value) ~= "table" or not value.IsA then
								args[i] = away(value)
							end
						end
						self.hear(message.name, table.unpack(args, 1, count))
					end)
				end
			end
			if self.line then
				mirror()
				self.line:step("down", world.now)
			end
			while heard < #world.sent do
				local message = world.sent[heard + 1]
				if self.lag and (message.at or 0) + self.lag > self.now then
					break
				end
				heard += 1
				if message.to == me and self.online ~= false then
					local args = away(message.args)
					self.hear(message.name, table.unpack(args, 1, table.maxn(message.args)))
				end
			end
		else
			self.now += dt
		end
		-- Not as a task: reading a file waits, and only the test itself can do that.
		while carried[1] and carried[1].at <= self.now do
			deliver((table.remove(carried, 1) :: any).names)
		end
		for i = #tasks, 1, -1 do
			local job = tasks[i]
			if job and job.at <= self.now then
				table.remove(tasks, i)
				resume(job.thread)
			end
		end
		for _, bound in table.clone(self.bound) do
			bound.act(dt)
		end
		local run = service("RunService")
		run.PreRender.fire(dt)
		run.RenderStepped.fire(dt)
		run.Stepped.fire(self.now, dt)
		run.PreSimulation.fire(dt)
		run.PostSimulation.fire(dt)
		run.Heartbeat.fire(dt)
		self.delta = nil
	end

	local input = service("UserInputService")
	local function use(kind: any)
		if self.last ~= kind then
			self.last = kind
			input.LastInputTypeChanged.fire(kind)
		end
	end

	function self.key(name: string)
		local key = (roblox.Enum.KeyCode :: any)[name]
		local what = { UserInputType = roblox.Enum.UserInputType.Keyboard, KeyCode = key }
		use(what.UserInputType)
		self.keys[key] = true
		input.InputBegan.fire(what, self.typing ~= nil)
		self.keys[key] = nil
		input.InputEnded.fire(what, self.typing ~= nil)
	end
	function self.move(x: number, y: number)
		self.mouse = roblox.Vector2.new(x, y)
		use(roblox.Enum.UserInputType.MouseMovement)
	end
	local function button(event: string, right: boolean?)
		local kinds = roblox.Enum.UserInputType
		local kind = if right then kinds.MouseButton2 else kinds.MouseButton1
		use(kind)
		self.keys[kind] = event == "InputBegan" or nil
		input[event].fire({ UserInputType = kind, KeyCode = NO_KEY }, false)
	end
	function self.down(right: boolean?)
		button("InputBegan", right)
	end
	function self.up(right: boolean?)
		button("InputEnded", right)
	end
	function self.wheel(by: number)
		input.InputChanged.fire({
			UserInputType = roblox.Enum.UserInputType.MouseWheel,
			Position = roblox.Vector3.new(0, 0, by),
		}, false)
	end
	-- A button of a controller.
	-- A button of a controller: pressed for good, let go, or both.
	local function button(name: string, begun: boolean)
		use(roblox.Enum.UserInputType.Gamepad1)
		local key = (roblox.Enum.KeyCode :: any)[name]
		local what = { KeyCode = key, UserInputType = roblox.Enum.UserInputType.Gamepad1 }
		local state = roblox.Enum.UserInputState
		if self.pad and table.find(self.pad.keys, key) then
			self.pad.act("", if begun then state.Begin else state.End, what)
		elseif begun then
			input.InputBegan.fire(what, false)
		else
			input.InputEnded.fire(what, false)
		end
	end
	function self.hold(name: string)
		button(name, true)
	end
	function self.letGo(name: string)
		button(name, false)
	end
	function self.push(name: string)
		button(name, true)
		button(name, false)
	end
	-- A finger that taps, or swipes when it goes somewhere.
	function self.touch(x: number, y: number, dx: number?, dy: number?)
		use(roblox.Enum.UserInputType.Touch)
		local what: any = {
			UserInputType = roblox.Enum.UserInputType.Touch,
			KeyCode = NO_KEY,
			Position = roblox.Vector3.new(x, y, 0),
		}
		input.InputBegan.fire(what, false)
		self.step(1 / 30)
		if dx or dy then
			for i = 1, 4 do
				what.Position = roblox.Vector3.new(x + (dx or 0) * i / 4, y + (dy or 0) * i / 4, 0)
				input.InputChanged.fire(what, false)
				self.step(1 / 30)
			end
		end
		input.InputEnded.fire(what, false)
	end

	-- What can be seen of the screens, back to front.
	function self.drawn(): { any }
		local list = {}
		local guis = {}
		for _, gui in player.PlayerGui:GetChildren() do
			if gui:IsA("ScreenGui") and gui.Enabled then
				table.insert(guis, gui)
			end
		end
		table.sort(guis, function(a: any, b: any)
			return a.DisplayOrder < b.DisplayOrder
		end)
		local function walk(gui: any, thing: any)
			for _, child in rawget(thing, MOCK).children do
				if child:IsA("GuiObject") and child.Visible then
					table.insert(list, {
						gui = gui.Name,
						thing = child,
						at = child.AbsolutePosition,
						size = child.AbsoluteSize,
					})
					walk(gui, child)
				end
			end
		end
		for _, gui in guis do
			walk(gui, gui)
		end
		return list
	end

	return self
end

return machine
