--!strict
-- Walking, sprinting, crouching, lying down, leaning and the camera height that goes with them.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Ailing = require(ReplicatedStorage.Shared.View.Ailing)
local Climb = require(ReplicatedStorage.Shared.Climb)
local Ease = require(ReplicatedStorage.Shared.Core.Ease)
local FreeHand = require("./FreeHand")
local Heave = require(ReplicatedStorage.Shared.View.Heave)
local Input = require("./Input")
local Settings = require("./Settings")
local Movement = require(ReplicatedStorage.Shared.Movement)
local Net = require(ReplicatedStorage.Shared.Net)
local ReachPose = require(ReplicatedStorage.Shared.View.ReachPose)
local Spring = require(ReplicatedStorage.Shared.Core.Spring)
local Stamina = require(ReplicatedStorage.Shared.Stamina)
local Tread = require(ReplicatedStorage.Shared.View.Tread)

local Mover = {}

local player = Players.LocalPlayer
local stance: Movement.Stance = "stand"
local eye = Spring.new(0, 9.5, 1) -- how far the eyes still are from where they belong, after a climb
local depth = 1 -- how far down a crouch goes
local pace = 1 -- how fast they walk, as a share of the usual
local ducks = false -- the crouch key came while off the ground
local rose = 0 -- got up this far since the last step, 1 from lying to standing
local lost = 0 -- the share of their speed a landing took
local softUntil = 0 -- the hands take the weight of coming down behind a wall
local limp = 0 -- which leg is bad: -1 the left one, 1 the right one
local faced: number? = nil -- where the body looked a frame ago, in radians
local aside = 0 -- a step to the side with the feet left where they are, -1 to 1
local stepping = 0 -- what the keys ask for
local leaning = 0 -- -1 left, 1 right: what the keys ask for, as others are told
local eased = 0 -- how far over they chose to stay, by degrees
local lean = 0 -- how far over they are
local bow, bowed = 0, Vector3.zero -- how far they bend over what they search, and where the head is then
local tilt, tilted = 0, 0 -- how far the view turns with it, and has turned so far
local sprinting = false
local stamina = Stamina.new()
local tread = Tread.new()
local heave = Heave.new()
local planted = false -- the left hand is on the ground
local treads = false -- the steps are counted here
local going = Vector3.zero -- studs per second across the ground
local controls: any = nil -- of Roblox: keys, thumbstick or touch
local jumped = false
local leaptAt: number? = nil -- in the air since then, by their own jump
local upAt = -1 -- when a jump key press got them up
local climb: { way: Climb.Way, done: number, hip: number }? = nil
local climbed = 0 -- the breath it takes

Mover.velocity = Vector3.zero
Mover.grounded = true
Mover.steer = nil :: Vector3? -- tools/studio walks with this instead of keys: a way across the world
Mover.wheel = nil :: ((way: number) -> boolean)? -- says whether the mouse wheel was for something in the hands
Mover.handsFull = false -- treating, eating: no hand to climb with

local function humanoid(): Humanoid?
	local character = player.Character
	local found = character and character:FindFirstChildOfClass("Humanoid")
	return if found and found.Health > 0 then found else nil
end

local function number(character: Instance, name: string, without: number): number
	return (character:GetAttribute(name) :: number?) or without
end

local function load(): number
	local character = player.Character
	return if character then number(character, "LoadShare", 0) else 0
end

local function setStance(new: Movement.Stance, side: number, step: number?, deep: number?)
	local to, down = step or 0, deep or depth
	rose += math.max(0, Movement.eye(new, down) - Movement.eye(stance, depth)) / -Movement.PRONE_EYE
	if stance ~= new or leaning ~= side or stepping ~= to or (new == "crouch" and depth ~= down) then
		if stance ~= new or depth ~= down then
			Heave.change(heave, stance, new, Movement.eye(new, down), Movement.slowness(load()))
		end
		stance, leaning, stepping, depth = new, side, to, down
		Net.event("Stance"):FireServer(new, side, down, to)
	end
end

function Mover.stance(): Movement.Stance
	return stance
end

-- How far over to the side, -1 to 1.
function Mover.lean(): number
	return Movement.over(lean)
end

-- Is there room from the body in this direction?
local function room(root: BasePart, from: Vector3, way: Vector3): number
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { root.Parent :: Instance, workspace.CurrentCamera :: Instance }
	local hit = workspace:Raycast(root.CFrame * from, root.CFrame:VectorToWorldSpace(way), params)
	return if hit then hit.Distance / way.Magnitude else 1
end

local LANDS = 3.3 -- studs from the middle of the body to the ground
local FEET = 5 -- studs under the body's middle where the ground is looked for

-- What a body can't go through, and nothing else.
local function solids(root: BasePart): RaycastParams
	local params = RaycastParams.new()
	params.CollisionGroup = "Players"
	params.RespectCanCollide = true
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { root.Parent :: Instance, workspace.CurrentCamera :: Instance }
	return params
end

local MIDDLE = 3 -- studs from the ground to the middle of the body
local LOWEST = 1.8 -- studs above the ground; what hangs lower was crawled under
local OVERHEAD = 4 -- studs from there up

-- Gets up as far as the ceiling lets them. `deep` is how far down they want to
-- stay: 0 is upright. False when they have to stay as they are.
local function getUp(root: BasePart, side: number, deep: number): boolean
	local from = root.Position - Vector3.new(0, MIDDLE - LOWEST, 0)
	local hit = workspace:Raycast(from, Vector3.new(0, OVERHEAD, 0), solids(root))
	local least = if hit then Movement.fits(LOWEST + hit.Distance) else 0
	if least == nil then
		return false
	end
	local down = math.max(deep, least)
	if down == 0 then
		setStance("stand", side)
	else
		setStance("crouch", side, 0, down)
	end
	return down == 0
end

local function startClimb(root: BasePart)
	local params = solids(root)
	local function cast(from: Vector3, move: Vector3): Climb.Hit?
		local hit = workspace:Raycast(from, move, params)
		return if hit then { at = hit.Position, normal = hit.Normal } else nil
	end
	local ground = cast(root.Position, Vector3.new(0, -FEET, 0))
	local look = root.CFrame.LookVector * Vector3.new(1, 0, 1)
	if ground and look.Magnitude > 0.01 then
		-- A little above it, or the lines run along the floor.
		local feet = ground.at + Vector3.new(0, 0.05, 0)
		local burden = load()
		local way = Climb.find(cast, feet, look.Unit, going:Dot(look.Unit), burden)
		local legs = number(root.Parent :: Instance, "SkillLegs", 1)
		if way and Stamina.can(stamina, Climb.breath(way), burden, legs) then
			local now = { way = way, done = 0, hip = root.Position.Y - feet.Y }
			climb, climbed = now, Climb.breath(way)
			going, lost, sprinting = Vector3.zero, 0, false
			FreeHand.reach("brace", way.edge)
			Net.event("Climb"):FireServer(way.edge, way.kind, way.up, way.time)
			FreeHand.linger(function(): boolean
				return climb == now and Climb.holds(way, now.done)
			end, ReachPose.LIES)
		end
	end
end

local SETTLES = 3.5 -- studs per second the knees give in with on top of something
local BEHIND = 1 -- seconds until they are down on the other side

-- Carries the body over. Gravity and the walking keys do nothing meanwhile.
-- What is left of a run goes on behind it.
local function stepClimb(root: BasePart, dt: number)
	local now = climb
	if now == nil then
		return
	end
	now.done = math.min(1, now.done + dt / now.way.time)
	local at = Climb.at(now.way, now.done) + Vector3.new(0, now.hip, 0)
	root.CFrame = CFrame.new(at) * root.CFrame.Rotation
	root.AssemblyLinearVelocity = Vector3.zero
	local head = Climb.head(now.way, now.done)
	tread.tip, tread.roll = head.pitch, head.roll
	if now.done == 1 then
		climb = nil
		local height = heave.height + head.down
		tread.dip:push(-SETTLES)
		softUntil = os.clock() + BEHIND
		local way = now.way
		going = ((way.to - way.from) * Vector3.new(1, 0, 1)).Unit * way.leave
		root.AssemblyLinearVelocity = going
		if way.crouch then
			setStance("crouch", 0, 0, 1)
		end
		Heave.place(heave, Movement.eye(stance, depth))
		eye.position += height - heave.height
	end
end

-- The share of the usual walk they have chosen.
function Mover.pace(): number
	return pace
end

function Mover.climbing(): boolean
	return climb ~= nil
end

function Mover.sprinting(): boolean
	return sprinting
end

-- The player's own steps, or nil where they walk some other way.
function Mover.tread(): Tread.Tread?
	return if treads then tread else nil
end

-- What the weight of the body does to the view and the gun, or nil likewise.
function Mover.heave(): Heave.Heave?
	return if treads then heave else nil
end

local BOOT_SPEED = 0.4 -- of the speed is left on one leg

-- One leg goes up against a door, if it can right now.
function Mover.kick(): boolean
	local body = humanoid()
	if
		body == nil
		or stance ~= "stand"
		or climb
		or not Mover.grounded
		or heave.kicked
		or not Heave.firm(heave)
		or not Movement.hurt(body.Parent :: Instance).sprint
	then
		return false
	end
	Heave.kick(heave)
	return true
end

-- Something hit them that came from this way across the world.
function Mover.shove(way: Vector3, hard: number)
	local body = humanoid()
	local root = body and body.RootPart
	if root then
		Heave.shove(heave, root.CFrame:VectorToObjectSpace(way), hard)
		lost = math.max(lost, 0.6 * hard)
	end
end

-- Which way the keys, the stick or the thumb ask for: x right, z backwards.
local function asked(body: Humanoid, camera: Camera): Vector3
	if Mover.steer then
		local _, yaw = camera.CFrame:ToOrientation()
		return (CFrame.Angles(0, yaw, 0):VectorToObjectSpace(Mover.steer))
	elseif controls == nil then
		-- Nothing to ask: what Roblox makes of it.
		local way = camera.CFrame:VectorToObjectSpace(body.MoveDirection) * Vector3.new(1, 0, 1)
		return if way.Magnitude > 1 then way.Unit else way
	end
	local way = controls:GetMoveVector() * Vector3.new(1, 0, 1)
	return if way.Magnitude > 1 then way.Unit else way
end

local LEAVES = 0.08 -- seconds until the feet are off the ground
local LONGEST = 2 -- seconds; then something is wrong with the jump

-- During a short jump Roblox still names the ground as the floor.
local function standing(body: Humanoid, root: BasePart): boolean
	local since = leaptAt and os.clock() - leaptAt
	if since and since < LONGEST then
		local down = root.AssemblyLinearVelocity.Y < 1
		if
			since < LEAVES
			or not down
			or workspace:Raycast(root.Position, Vector3.new(0, -LANDS, 0), solids(root)) == nil
		then
			return false
		end
	end
	leaptAt = nil
	return body.FloorMaterial ~= Enum.Material.Air
end

local REACH = 1.7 -- studs from the middle of the body to a wall it leans on
local CATCH = 5 -- studs per second the wish may be ahead of the body

-- Roblox starts and stops people at once. This walks them there instead.
local function walk(body: Humanoid, root: BasePart, camera: Camera, way: Vector3, top: number, dt: number)
	local _, yaw = camera.CFrame:ToOrientation()
	local wanted = CFrame.Angles(0, yaw, 0):VectorToWorldSpace(way) * top * Movement.askew(way.X, -way.Z)
	if Input.shut() then
		wanted = Vector3.zero
	end
	-- Against a wall no speed builds up.
	local real = root.AssemblyLinearVelocity * Vector3.new(1, 0, 1)
	if going.Magnitude > real.Magnitude + CATCH then
		going = going.Unit * (real.Magnitude + CATCH)
	end
	going = Movement.glide(going, wanted, Mover.grounded, load(), dt)
	if going.Magnitude > 0.05 then
		local wall = workspace:Raycast(root.Position, going.Unit * REACH, solids(root))
		if wall then
			going = Movement.along(going, wall.Normal)
		end
	end
	local speed = going.Magnitude
	body.WalkSpeed = speed
	body:Move(if speed > 0.05 then going / speed else Vector3.zero, false)
end

local EASES_AHEAD = 0.1 -- of a lean, that the keys may be ahead of the body
local LEFT = 0.75 -- studs beside the middle
local AIMS = 0.3 -- with the sights up further than this both hands stay on the gun

-- The left hand on the ground, while they get down, get up or crawl.
local function plant(root: BasePart, aim: number)
	local ahead = if aim < AIMS then Heave.plants(heave) else nil
	if ahead and not planted and FreeHand.kind() == nil then
		local over = root.CFrame * Vector3.new(-LEFT, 0, -ahead)
		local hit = workspace:Raycast(over, Vector3.new(0, -FEET, 0), solids(root))
		if hit then
			local this = heave
			FreeHand.reach("plant", hit.Position)
			FreeHand.linger(function(): boolean
				return this == heave and Heave.plants(this) ~= nil
			end, 0.3)
		end
	end
	planted = ahead ~= nil
end

local GROPES = 0.2 -- of the speed is left with a hand on the ground
local FURTHER = 48 -- studs per second; that was a deeper drop than the wall is high
local SOFT = 14 -- studs per second a landing behind a wall feels like at most

-- A hard landing goes into the legs before the next step does.
local function land(burden: number, dt: number)
	lost = Movement.steadied(lost, burden, dt)
	if tread.fell == 0 or not Mover.grounded then
		return
	elseif os.clock() < softUntil and tread.fell < FURTHER then
		tread.fell = math.min(tread.fell, SOFT)
	end
	Heave.land(heave, tread.fell, burden)
	local share = Movement.land(tread.fell, burden, limp)
	if share > lost then
		lost = share
		going *= 1 - share
	end
end

-- A leg that breaks under them gives way; one that was bad before only drags.
local function favour(now: number)
	local worse = math.abs(now) - math.abs(limp)
	limp = now
	if worse > Ailing.BREAKS and stance ~= "prone" and climb == nil and Mover.grounded then
		Heave.buckle(heave, math.sign(now))
		lost = math.max(lost, Ailing.BUCKLES)
		going *= 1 - Ailing.BUCKLES
	end
end

-- How loaded they are, 0 to 1.
Mover.load = load

function Mover.stamina(): Stamina.Stamina
	return stamina
end

-- Runs before the camera each frame. `aim` is how far the sights are up, `busy`
-- is true while the hands can't sprint (reloading, shooting). `held` is what
-- aiming costs the arms.
function Mover.step(dt: number, aim: number, busy: boolean, held: { burden: number, breath: number }?)
	local body = humanoid()
	if body == nil then
		return
	end
	local root = body.RootPart
	local camera = workspace.CurrentCamera
	if root == nil or camera == nil then
		return
	end
	stepClimb(root, dt)
	Mover.velocity = root.AssemblyLinearVelocity
	Mover.grounded = standing(body, root)
	local way = asked(body, camera)
	-- With Alt the keys to the side lean instead, a little at a time, and it stays.
	local steps = Input.held("aside")
	local easing = 0
	if steps and stance ~= "prone" and climb == nil then
		easing = way.X
		way *= Vector3.new(0, 1, 1)
	end
	local forward = -way.Z
	local wants = Input.held("sprint") and not Input.held("aim") -- then it holds the breath
	local burden = load()
	local slowness = Movement.slowness(burden)
	if wants and forward > 0.5 and stance ~= "stand" and climb == nil then
		getUp(root, leaning, 0)
	end
	if ducks and Mover.grounded and climb == nil then
		ducks = false
		setStance("crouch", leaning, 0, 1)
	end
	local hurt = Movement.hurt(body.Parent :: Instance)
	sprinting = wants
		and climb == nil
		and hurt.sprint
		and Stamina.canSprint(stamina)
		and Heave.firm(heave)
		and Movement.canSprint(stance, forward, Input.held("aim"), busy)
	if sprinting then
		pace = 1
	end
	local character = body.Parent :: Instance
	Stamina.step(stamina, dt, {
		sprinting = sprinting,
		jumped = jumped,
		aiming = aim > 0.5,
		burden = held and held.burden,
		breath = held and held.breath,
		load = burden,
		legs = number(character, "SkillLegs", 1),
		slow = character:GetAttribute("HurtSlow") == true,
		climbed = climbed,
		rose = rose,
		walking = if climb then 0 else going.Magnitude / Movement.WALK,
	})
	jumped, climbed, rose = false, 0, 0
	favour(number(character, "Limp", 0))
	body.JumpPower = if Stamina.canJump(stamina)
			and stance == "stand"
			and climb == nil
			and hurt.sprint -- not off a broken leg
			and Heave.firm(heave)
			and os.clock() - upAt > 0.4
		then Movement.jump(burden)
		else 0
	land(burden, dt)
	if climb then
		body:Move(Vector3.zero, false)
	else
		local top = Movement.speed(stance, sprinting, aim, depth, pace) * hurt.speed * (1 - lost)
		if heave.kicked then
			top *= BOOT_SPEED
		elseif not Heave.firm(heave) then
			top *= GROPES
		elseif stance == "prone" then
			top *= Heave.surge(heave)
		else
			top *= 1 - Ailing.DRAGS * Tread.bad(tread)
		end
		walk(body, root, camera, way, top, dt)
	end
	treads = true
	Tread.step(
		tread,
		root.CFrame:VectorToObjectSpace(Mover.velocity),
		Mover.grounded or climb ~= nil,
		dt,
		if stance == "prone" then 0 else limp
	)
	local side = (if Input.held("leanRight") then 1 else 0) - (if Input.held("leanLeft") then 1 else 0)
	if sprinting or stance == "prone" or climb then
		side, eased = 0, 0
	end
	-- With Alt it's a step instead, and only while standing still.
	local still = way.Magnitude < 0.1
	local aims = eased
	if side ~= 0 and not steps then
		aims, eased = side, 0
	elseif easing ~= 0 then
		-- Not on into a wall, or they'd have to come all the way back from there.
		if math.abs(easing) > 0.1 and eased * easing > 0 then
			eased = math.clamp(eased, -math.abs(lean) - EASES_AHEAD, math.abs(lean) + EASES_AHEAD)
		end
		eased = math.clamp(eased + easing * dt / Movement.LEAN_SLOW / slowness, -1, 1)
		aims = eased
	end
	setStance(stance, Movement.told(aims), if steps and still then side else 0)
	local _, yaw = root.CFrame:ToOrientation()
	local turned = if faced then (yaw - faced + math.pi) % (2 * math.pi) - math.pi else 0
	faced = yaw
	Heave.step(heave, dt, {
		velocity = root.CFrame:VectorToObjectSpace(Mover.velocity),
		grounded = Mover.grounded and climb == nil,
		stance = stance,
		sprinting = sprinting,
		lean = Mover.lean(),
		load = burden,
		turn = turned / math.max(dt, 1e-3),
	}, Tread.beat(tread))
	plant(root, aim)
	eye.speed = 9.5 / slowness
	local height = eye:step(dt) + (if climb then Climb.head(climb.way, climb.done).down else 0)
	local bob = Settings.get().bob
	local weight = Heave.head(heave, aim, bob, Tread.beat(tread)).offset
	-- Not further than the wall next to the head.
	local space = 1
	if aims ~= 0 then
		local reach = Vector3.new(math.sign(aims) * (Movement.LEAN_SIDE + 0.4), 0, 0)
		space = math.max(0, room(root, Vector3.new(0, 1.5 + height + heave.height, 0), reach) - 0.3) / 0.7
	end
	lean = Ease.approach(lean, math.clamp(aims, -space, space), dt / Movement.LEAN_TIME / slowness)
	local free = 1
	if stepping ~= 0 then
		local reach = Vector3.new(stepping * (Movement.ASIDE + 0.6), 0, 0)
		free = math.max(0, room(root, Vector3.new(0, 0.5, 0), reach) - 0.33) / 0.67
	end
	aside = Ease.approach(aside, stepping * free, dt / Movement.LEAN_TIME / slowness)
	local stepped = Ease.smooth(math.abs(aside)) * math.sign(aside) * Movement.ASIDE
	local low, into = FreeHand.bent()
	if low and stance ~= "prone" and climb == nil then
		local head = Vector3.new(0, 1.5 + height, 0)
		local spot = root.CFrame:PointToObjectSpace(low) - head
		local to = ReachPose.bend(spot, into)
		-- Not into a wall or a shelf above it.
		local far = math.max(to.Magnitude, 1e-3)
		bowed = to * math.clamp((room(root, head, to * ((far + 0.5) / far)) * (far + 0.5) - 0.5) / far, 0, 1)
		tilt = ReachPose.tilt(spot, bowed)
	end
	-- Down on the knees takes longer than a nod.
	bow = Ease.approach(bow, if low then 1 else 0, dt / ReachPose.BENDS / (1 + 0.3 * bowed.Magnitude))
	if bow > 0 or tilted ~= 0 then
		local camera = workspace.CurrentCamera
		local now = tilt * Ease.smooth(bow)
		camera.CFrame *= CFrame.Angles(now - tilted, 0, 0)
		tilted = now
	end
	local over = Mover.lean()
	body.CameraOffset = bowed * Ease.smooth(bow)
		+ Vector3.new(over * Movement.LEAN_SIDE + stepped, height - math.abs(over) * Movement.LEAN_DOWN, 0)
		+ weight
		+ Tread.head(tread, aim, bob).offset
end

function Mover.start()
	task.spawn(function()
		local scripts = player:WaitForChild("PlayerScripts")
		local module = scripts:WaitForChild("PlayerModule", 30)
		if module then
			controls = (require)(module):GetControls()
		end
	end)
	Input.onPressed("crouch", function()
		local body = humanoid()
		local root = body and body.RootPart
		if root == nil then
			return
		elseif stance == "crouch" then
			getUp(root, leaning, 0)
		elseif stance == "prone" then
			getUp(root, 0, 1)
		elseif climb or not Mover.grounded then
			ducks = not ducks -- the legs do that once they are down
		else
			setStance("crouch", leaning, 0, 1)
		end
	end)
	-- The wheel sets how fast they walk, and how far down they are while the
	-- crouch key is held.
	UserInputService.InputChanged:Connect(function(input)
		local up = math.sign(input.Position.Z)
		if input.UserInputType ~= Enum.UserInputType.MouseWheel or up == 0 or Input.inMenu() then
			return
		elseif Input.held("crouch") then
			local body = humanoid()
			local root = body and body.RootPart
			if stance == "crouch" and root then
				local deep = Movement.deeper(depth, -up)
				if up > 0 then
					getUp(root, leaning, deep)
				else
					setStance("crouch", leaning, stepping, deep)
				end
			elseif stance == "stand" and up < 0 and climb == nil and Mover.grounded then
				setStance("crouch", leaning, 0, Movement.CROUCH_STEP)
			end
		elseif not (Mover.wheel and Mover.wheel(up)) then
			pace = Movement.paced(pace, up)
		end
	end)
	for action, up in { zoomIn = 1, zoomOut = -1 } :: { [string]: number } do
		Input.onPressed(action :: Input.Action, function()
			if Mover.wheel then
				Mover.wheel(up)
			end
		end)
	end
	Input.onPressed("prone", function()
		local body = humanoid()
		local root = body and body.RootPart
		if stance == "prone" then
			if root then
				getUp(root, 0, 1)
			end
		elseif
			root
			and climb == nil
			and Mover.grounded
			and room(root, Vector3.new(0, -2, 0), Vector3.new(0, 0, Movement.PRONE_LENGTH)) == 1
		then
			setStance("prone", 0)
		end
	end)
	-- Jumping gets you up first, or over what is in front of you.
	UserInputService.JumpRequest:Connect(function()
		local body = humanoid()
		local root = body and body.RootPart
		if stance ~= "stand" and not Input.inMenu() then
			if root and climb == nil and getUp(root, leaning, 0) then
				upAt = os.clock()
			end
			return
		end
		if
			root
			and climb == nil
			and Mover.grounded
			and not Mover.handsFull
			and os.clock() - upAt > 0.4
			and not Input.inMenu()
			and Movement.hurt(root.Parent :: Instance).sprint
		then
			startClimb(root)
		end
	end)
	local function added(character: Model)
		stance, leaning, lean, climb = "stand", 0, 0, nil
		depth, stepping, aside, bow, tilted = 1, 0, 0, 0, 0
		FreeHand.bend(nil)
		faced, eased = nil, 0
		limp = number(character, "Limp", 0) -- hurt before they came
		pace, ducks, rose, lost, climbed, softUntil = 1, false, 0, 0, 0, 0
		stamina = Stamina.new()
		tread, heave, going, leaptAt = Tread.new(), Heave.new(), Vector3.zero, nil
		eye.position, eye.velocity, planted = 0, 0, false
		local body = character:WaitForChild("Humanoid") :: Humanoid
		body.UseJumpPower = true
		body.JumpPower = Movement.JUMP
		body.Jumping:Connect(function(active)
			if active and climb == nil then
				jumped, leaptAt = true, os.clock()
			end
		end)
	end
	player.CharacterAdded:Connect(added)
	if player.Character then
		added(player.Character)
	end
end

return Mover
