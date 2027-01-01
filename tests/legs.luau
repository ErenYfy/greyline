--!strict
-- The real client/Mover in a small world of boxes: keys go in, a body walks,
-- jumps and climbs, and a camera sits on its head. Enough physics to see
-- whether a move holds together, not a copy of Roblox.
local fs = require("@lune/fs")
local harness = require("./harness")
local instances = require("./instances")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local CFrame, Vector3 = roblox.CFrame, harness.Vector3
local Climb = harness.shared("Climb")
local Heave = harness.shared("View/Heave")
local Tread = harness.shared("View/Tread")
local WorldSounds = harness.shared("WorldSounds")

export type Box = { from: any, to: any }

local Legs = {}

function Legs.box(x: number, y: number, z: number, w: number, h: number, d: number): Box
	return { from = Vector3.new(x, y, z), to = Vector3.new(x + w, y + h, z + d) }
end

-- Like Roblox's: a line that starts inside a box doesn't see it.
function Legs.caster(boxes: { Box })
	return function(from: any, move: any): any
		local best, found = 1, nil
		for _, one in boxes do
			local enter, leave, side = -math.huge, math.huge, nil
			for _, axis in { "X", "Y", "Z" } do
				local a, m = from[axis], move[axis]
				local low, high = one.from[axis], one.to[axis]
				if math.abs(m) < 1e-9 then
					if a < low or a > high then
						enter = math.huge
					end
				else
					local first, second = (low - a) / m, (high - a) / m
					if first > second then
						first, second = second, first
					end
					if first > enter then
						enter, side = first, axis
					end
					leave = math.min(leave, second)
				end
			end
			if enter >= 0 and enter <= leave and enter <= best then
				best = enter
				local n = { X = 0, Y = 0, Z = 0 }
				n[side :: any] = -math.sign(move[side :: any])
				found = { at = from + move * enter, normal = Vector3.new(n.X, n.Y, n.Z) }
			end
		end
		return found
	end
end

local GRAVITY = 196.2
local MIDDLE = 3 -- studs from the ground to the middle of the body
local WIDE = 1 -- half as wide as a body
local STEP = 1 -- studs somebody just walks up

local function enum(kind: string): any
	return setmetatable({}, {
		__index = function(self, name)
			local item = { Name = name, EnumType = kind }
			rawset(self, name, item)
			return item
		end,
	})
end

-- `attributes` are the character's, such as LoadShare.
function Legs.new(boxes: { Box }, attributes: { [string]: any }?): any
	local cast = Legs.caster(boxes)
	local clock = 100
	local Enum = {
		UserInputType = enum("UserInputType"),
		Material = enum("Material"),
		RaycastFilterType = enum("RaycastFilterType"),
	}
	local character: any = { attributes = attributes or {} }
	function character.GetAttribute(_, name: string): any
		return character.attributes[name]
	end
	local root: any = {
		Parent = character,
		CFrame = CFrame.new(0, MIDDLE, 0),
		AssemblyLinearVelocity = Vector3.zero,
	}
	setmetatable(root, {
		__index = function(self, key)
			return if key == "Position" then rawget(self, "CFrame").Position else nil
		end,
	})
	local body: any = {
		Parent = character,
		RootPart = root,
		Health = 100,
		WalkSpeed = 0,
		JumpPower = 0,
		CameraOffset = Vector3.zero,
		MoveDirection = Vector3.zero,
		FloorMaterial = Enum.Material.Concrete,
		Jumping = instances.signal(),
	}
	local moves = Vector3.zero
	function body.Move(_, way)
		moves = way
	end
	function character.FindFirstChildOfClass()
		return body
	end
	function character.WaitForChild()
		return body
	end

	local camera: any = { CFrame = CFrame.new(0, MIDDLE + 1.5, 0) }
	local workspace: any = { CurrentCamera = camera }
	function workspace.Raycast(_, from, move)
		local hit = cast(from, move)
		return hit and { Position = hit.at, Normal = hit.normal, Distance = (hit.at - from).Magnitude }
	end
	local wheel, jump = instances.signal(), instances.signal()
	local keys: { [string]: () -> () } = {}
	local held: { [string]: boolean } = {}
	local reached: { any } = {}
	local sent: { any } = {}
	local player: any = { Character = character, CharacterAdded = instances.signal() }
	local controls = { way = Vector3.zero }
	function controls.GetMoveVector()
		return controls.way
	end
	function player.WaitForChild()
		return player
	end
	function player.GetControls()
		return controls
	end
	local function shared(path: string): any
		return setmetatable({ path = path }, {
			__index = function(_, inner)
				return shared(if path == "" then inner else `{path}/{inner}`)
			end,
		})
	end
	local services = {
		Players = { LocalPlayer = player },
		ReplicatedStorage = { Shared = shared("") },
		UserInputService = { InputChanged = wheel, JumpRequest = jump },
	}
	local fakes: { [any]: any } = {
		[player] = player,
		["./Input"] = {
			held = function(action)
				return held[action] == true
			end,
			shut = function()
				return false
			end,
			inMenu = function()
				return false
			end,
			onPressed = function(action, callback)
				keys[action] = callback
			end,
		},
		["./Settings"] = {
			get = function()
				return { bob = 1 }
			end,
		},
		["./FreeHand"] = {
			bend = function() end,
			bent = function() end,
			kind = function()
				return nil
			end,
			reach = function(kind, spot)
				table.insert(reached, { kind = kind, spot = spot, since = clock })
			end,
			linger = function(still, at)
				reached[#reached].still, reached[#reached].stays = still, at or 0
			end,
		},
		Net = {
			event = function()
				return {
					FireServer = function(_, ...)
						table.insert(sent, { ... })
					end,
				}
			end,
		},
	}
	local environment = setmetatable({
		CFrame = CFrame,
		Vector3 = Vector3,
		Enum = Enum,
		RaycastParams = {
			new = function()
				return {}
			end,
		},
		os = {
			clock = function()
				return clock
			end,
		},
		task = {
			spawn = function(run, ...)
				run(...)
			end,
		},
		workspace = workspace,
		game = {
			GetService = function(_, name)
				return (services :: any)[name]
			end,
		},
		require = function(what: any)
			local path = if type(what) == "string" then what else rawget(what, "path") or what
			return fakes[path] or harness.shared(path)
		end,
	}, { __index = getfenv() })
	local run = luau.load(
		luau.compile(fs.readFile("src/client/Mover.luau")),
		{ debugName = "Mover", environment = environment :: any }
	)
	local mover = run()
	mover.start()

	local legs: any = {
		mover = mover,
		root = root,
		camera = camera,
		body = body,
		held = held,
		controls = controls,
		reached = reached,
		sent = sent,
		attributes = character.attributes,
		yaw = 0, -- radians, to the left
		pitch = 0,
		heard = {}, -- footfalls: volume and when
	}
	local up, steps = 0, 0
	local rise = Climb.rise()

	function legs.press(action: string)
		held[action] = true
		keys[action]()
	end
	function legs.wheel(way: number)
		wheel.fire({
			UserInputType = Enum.UserInputType.MouseWheel,
			Position = Vector3.new(0, 0, way),
		})
	end
	function legs.ceiling(): number
		local hit = cast(root.Position, Vector3.new(0, 100, 0))
		return if hit then hit.at.Y else math.huge
	end
	-- The highest ground under the body.
	local function floor(): number
		local best = -math.huge
		for _, x in { -0.4, 0, 0.4 } do
			for _, z in { -0.4, 0, 0.4 } do
				local hit = cast(root.Position + Vector3.new(x, -MIDDLE + STEP, z), Vector3.new(0, -100, 0))
				best = math.max(best, if hit then hit.at.Y else -math.huge)
			end
		end
		return best
	end
	function legs.jump()
		jump.fire()
		if not mover.climbing() and body.JumpPower > 0 and body.FloorMaterial ~= Enum.Material.Air then
			up = body.JumpPower
			root.AssemblyLinearVelocity += Vector3.new(0, up, 0)
			body.Jumping.fire(true)
		end
	end

	function legs.step(dt: number, aim: number?)
		clock += dt
		local turn = CFrame.Angles(0, legs.yaw, 0)
		root.CFrame = CFrame.new(root.Position) * turn
		camera.CFrame = CFrame.new(camera.CFrame.Position) * turn * CFrame.Angles(legs.pitch, 0, 0)
		local climbing = mover.climbing()
		local before = root.Position
		mover.step(dt, aim or 0, false)
		if mover.climbing() then
			up = 0
			body.FloorMaterial = Enum.Material.Air
		else
			if climbing then
				up = root.AssemblyLinearVelocity.Y
			end
			-- What the humanoid makes of it.
			local flat = moves * body.WalkSpeed
			for _, axis in { Vector3.new(1, 0, 0), Vector3.new(0, 0, 1) } do
				local along = axis * flat:Dot(axis)
				for _, y in { -MIDDLE + STEP, 0, 1.5 } do
					if
						along.Magnitude > 1e-6
						and cast(
							root.Position + Vector3.new(0, y, 0),
							along.Unit * (WIDE + along.Magnitude * dt)
						)
					then
						flat -= along
						break
					end
				end
			end
			up -= GRAVITY * dt
			local at = root.Position + flat * dt + Vector3.new(0, up * dt, 0)
			root.CFrame = CFrame.new(at) * turn
			local ground = floor() + MIDDLE
			if at.Y <= ground and up <= 0 then
				at = Vector3.new(at.X, ground, at.Z)
				up = 0
			end
			body.FloorMaterial = if up == 0 then Enum.Material.Concrete else Enum.Material.Air
			root.CFrame = CFrame.new(at) * turn
			root.AssemblyLinearVelocity = flat + Vector3.new(0, up, 0)
		end
		-- The camera on the head, and what GunController does to it.
		local tread = mover.tread()
		local head, heave = Tread.head(tread, aim or 0), mover.heave()
		local weight = Heave.head(heave, aim or 0, 1, Tread.beat(tread))
		camera.CFrame = CFrame.new(root.CFrame * (Vector3.new(0, 1.5, 0) + body.CameraOffset))
			* turn
			* CFrame.Angles(
				legs.pitch + head.pitch + weight.pitch,
				0,
				head.roll + weight.roll - math.rad(8) * Heave.over(heave)
			)
		local way = root.Position - before
		local flat = (way * Vector3.new(1, 0, 1)).Magnitude
		if tread.steps ~= steps and mover.grounded then
			local loud =
				WorldSounds.step(flat / dt, mover.stance() ~= "stand", character.attributes.LoadShare)
			table.insert(legs.heard, { what = "step", volume = loud or 0, at = clock - 100 })
		end
		steps = tread.steps
		local over = Climb.noise(rise, way.Y, flat, dt)
		if over then
			table.insert(legs.heard, { what = "climb", volume = over, at = clock - 100 })
		end
		legs.speed = flat / dt
		legs.clock = clock
	end
	-- Goes on for so many seconds; `each` runs after every frame.
	function legs.go(seconds: number, dt: number?, each: ((t: number) -> ())?)
		local step = dt or 1 / 60
		for i = 1, math.round(seconds / step) do
			legs.step(step)
			if each then
				each(i * step)
			end
		end
	end
	return legs
end

return Legs
