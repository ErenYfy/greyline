--!strict
-- Swings the doors you see, turns their handles, and offers to open the one you
-- look at. A tap pushes it open; as long as the key is held it's eased, so it
-- can stand open a crack. With the sprint key down, or once a locked one has said
-- no, the same key kicks it.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local DoorSounds = require("./DoorSounds")
local Ease = require(ReplicatedStorage.Shared.Core.Ease)
local FreeHand = require("./FreeHand")
local GunController = require("./GunController")
local Input = require("./Input")
local Interact = require("./Interact")
local Inventory = require(ReplicatedStorage.Shared.Inventory)
local InventoryClient = require("./InventoryClient")
local Items = require(ReplicatedStorage.Shared.Items)
local KickPose = require(ReplicatedStorage.Shared.View.KickPose)
local Layout = require(ReplicatedStorage.Shared.Map.Doors)
local Mover = require("./Mover")
local Net = require(ReplicatedStorage.Shared.Net)
local Pool = require("./Effects/Pool")
local Sleeves = require("./Sleeves")

local Doors = {}

-- What one looks like now: `turn` degrees, on its way from `from` to `goal`.
type Shown = {
	turn: number,
	from: number,
	goal: number?, -- nil for one that just arrived, standing who knows how
	at: number, -- when it was pushed
	pressed: number, -- when the handle went down
	burst: boolean, -- the last time it moved, a boot did it
	bursts: any, -- how often so far
	kicks: any, -- and how many it held
	kickedAt: number,
	triedAt: number, -- the player found it locked
	handles: { { part: BasePart, rest: CFrame } }, -- from the hinge
}

local CONE = math.cos(math.rad(32))
local REACH = Layout.REACH - 1
local PRESS = { 0, 0.07, 0.3, 0.45 } -- seconds: a handle goes down, stays, comes back up
local REMEMBERS = 12 -- seconds they know that one is locked
local SETTLED = 1.2 -- seconds after which nothing moves any more

local shown: { [Model]: Shown } = {}
local held: Model? = nil -- the one under the player's hand

local function place(model: Model, look: Model, hinge: CFrame, s: Shown, now: number)
	local at = Layout.at(hinge, s.turn + Layout.shudder(now - s.kickedAt))
	look:PivotTo(at)
	local since = now - s.pressed
	local down = if held == model then 1 else Ease.window(since, PRESS[1], PRESS[2], PRESS[3], PRESS[4])
	for _, handle in s.handles do
		handle.part:PivotTo(
			at
				* CFrame.new(handle.rest.Position)
				* CFrame.Angles(0, 0, math.rad(Layout.PRESSED * down))
				* handle.rest.Rotation
		)
	end
end

-- Wood splits where the lock was, and dust comes off the frame. A pane gives
-- nothing off.
local function splinter(model: Model, hinge: CFrame, broken: boolean)
	local leaf = model:FindFirstChild("Leaf") :: BasePart?
	if leaf == nil or Pool.lost(hinge.Position) then
		return
	end
	local wide, wood = leaf.Size.X, model:GetAttribute("Material") == "wood"
	local eye = workspace.CurrentCamera.CFrame.Position
	local toward = if hinge:PointToObjectSpace(eye).Z > 0 then 1 else -1
	local function puff(x: number, y: number, out: number, size: number)
		local spot = hinge * Vector3.new(x, y, 0.15 * out)
		Pool.play(
			if wood then "hit_wood" else "hit_plaster",
			CFrame.lookAt(spot, spot + hinge:VectorToWorldSpace(Vector3.new(-0.3, 0.1, out)), Vector3.yAxis),
			size
		)
	end
	puff(wide - 0.25, 3.3, toward, if broken then 1.7 else 0.7)
	if broken then
		puff(wide - 0.1, 3.7, -toward, 1.5)
		puff(wide * 0.5, 6.8, toward, 0.9)
	end
end

-- Whoever stands behind one that flies open is knocked aside.
local function knocked(model: Model, hinge: CFrame, turn: number)
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local leaf = model:FindFirstChild("Leaf") :: BasePart?
	if root and leaf then
		local way = math.sign(turn)
		local hard = Layout.hits(hinge, way, leaf.Size.X, root.Position)
		if hard > 0 then
			Mover.shove(hinge:VectorToWorldSpace(Vector3.new(0, 0, -way)), hard)
		end
	end
end

local function step(dt: number)
	local now = os.clock()
	for model, s in shown do
		local goal, hinge = model:GetAttribute("Turn"), model:GetAttribute("Hinge")
		local look = model:FindFirstChild("Look") :: Model?
		if type(goal) ~= "number" or typeof(hinge) ~= "CFrame" or look == nil then
			continue
		end
		if goal ~= s.goal then
			if s.goal == nil then
				s.turn = goal -- it stood like that before anyone looked
				for _, part in look:GetDescendants() do
					if part:IsA("BasePart") and string.sub(part.Name, 1, 6) == "Handle" then
						table.insert(
							s.handles,
							{ part = part, rest = look:GetPivot():Inverse() * part:GetPivot() }
						)
					end
				end
				look:PivotTo(Layout.at(hinge, goal))
			elseif s.goal == 0 and now - s.pressed > 1 then
				s.pressed = now -- somebody else's hand
			end
			local bursts = model:GetAttribute("Bursts")
			s.burst = s.goal ~= nil and bursts ~= s.bursts
			s.bursts = bursts
			if s.burst then
				splinter(model, hinge, model:GetAttribute("Broken") == true)
				knocked(model, hinge, goal)
			end
			s.from, s.goal, s.at = s.turn, goal, now - dt
		end
		local kicks = model:GetAttribute("Kicks")
		if kicks ~= s.kicks then
			s.kicks, s.kickedAt = kicks, now
			splinter(model, hinge, false)
		end
		local since = now - s.at
		if model:GetAttribute("Slow") or held == model then
			s.turn = Ease.approach(s.turn, goal, Layout.SLOW * 1.15 * dt)
			s.from, s.at = s.turn, now
		elseif since < SETTLED and s.from ~= goal then
			s.turn = Layout.swing(s.from, goal, since, s.burst)
		elseif s.turn ~= goal then
			s.turn = goal
		elseif now - s.pressed > SETTLED and now - s.kickedAt > SETTLED then
			continue
		end
		place(model, look, hinge, s, now)
	end
end

local function add(thing: Instance)
	if thing:IsA("Model") then
		shown[thing] = {
			turn = 0,
			from = 0,
			goal = nil,
			at = -10,
			pressed = -10,
			burst = false,
			bursts = thing:GetAttribute("Bursts"),
			kicks = thing:GetAttribute("Kicks"),
			kickedAt = -10,
			triedAt = -100,
			handles = {},
		}
	end
end

-- The key they have for a locked door.
local function keyFor(model: Model): string?
	local key, person = model:GetAttribute("Key"), InventoryClient.person()
	local shut = model:GetAttribute("Locked") and not model:GetAttribute("Open")
	return if shut and type(key) == "string" and person and Inventory.first(person, key) then key else nil
end

-- Whether they know by now that it's locked, and that a boot could help.
local function stubborn(model: Model): boolean
	local s = shown[model]
	return s ~= nil
		and os.clock() - s.triedAt < REMEMBERS
		and model:GetAttribute("Locked") == true
		and Layout.gives(model)
end

local function words(model: Model): string
	if not model:GetAttribute("Locked") then
		local turn = model:GetAttribute("Turn")
		local open = type(turn) == "number" and math.abs(turn) >= Layout.ASIDE
		if open then
			return "[F]  Close, hold to do it quietly"
		end
		return if Input.held("sprint") then "[F]  Kick it open" else "[F]  Open, hold to do it quietly"
	end
	local key = keyFor(model)
	if key then
		local def = Items.get(key)
		return `[F]  Unlock with {if def then def.name else "the key"}`
	end
	local mains = model:GetAttribute("Mains") == true
	if not mains and stubborn(model) then
		return "[F]  Barred, kick it in"
	end
	local needs = model:GetAttribute("Key")
	local def = if type(needs) == "string" then Items.get(needs) else nil
	return "[lock]  " .. Layout.why(mains, if def then def.name else nil)
end

local GRIP = 0.16 -- studs from the axis of a handle to where the hand takes it

-- Where the hand goes: the handle on this side, or where one would be.
local function handleOf(door: Model, hinge: CFrame, leaf: BasePart): () -> Vector3
	local s = shown[door]
	local eye = workspace.CurrentCamera.CFrame.Position
	local stands = Layout.at(hinge, if s then s.turn else 0)
	local near: CFrame? = nil
	for _, handle in if s then s.handles else {} do
		if
			near == nil
			or (stands * handle.rest.Position - eye).Magnitude < (stands * near.Position - eye).Magnitude
		then
			near = handle.rest
		end
	end
	local turn = door:GetAttribute("Turn")
	local middle = Layout.at(hinge, if type(turn) == "number" then turn else 0):Inverse()
		* leaf.CFrame.Position
	local spot = if near
		then near.Position - Vector3.new(GRIP * math.sign(middle.X), 0, 0)
		else Vector3.new(middle.X * 1.75, middle.Y - 0.3, 0)
	return function(): Vector3
		return Layout.at(hinge, if s then s.turn else 0) * spot
	end
end

-- Keeps moving it while the key is down.
local function ease(door: Model)
	local function near(): boolean
		local character = Players.LocalPlayer.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local leaf = door:FindFirstChild("Leaf") :: BasePart?
		return root ~= nil and leaf ~= nil and (leaf.Position - root.Position).Magnitude <= Layout.REACH
	end
	held = door
	Net.event("DoorUse"):FireServer(door, "ease")
	FreeHand.linger(function(): boolean
		return held == door
	end)
	task.spawn(function()
		while Input.held("interact") and not Input.inMenu() and near() and FreeHand.kind() == "push" do
			RunService.Heartbeat:Wait()
		end
		if held == door then
			held = nil
		end
		Net.event("DoorUse"):FireServer(door, "stop")
	end)
end

local leg: Sleeves.Sleeves? = nil
local legIn: Camera? = nil
local farOff = 0 -- studs from the eyes to the door the leg goes for
local warm: string? = nil -- what was worn when its pictures were fetched
local warmTill = 0
local WARMING = 3 -- seconds
local kicking = false
local SPECK = CFrame.new(0.3, -0.5, -0.8) -- from the eyes, at the lower edge of the view

-- The leg in front of the eyes. It hangs on the body, so it doesn't tip with the view.
local function drawLeg()
	local heave, camera = Mover.heave(), workspace.CurrentCamera
	local since = heave and heave.kicked
	local character = Players.LocalPlayer.Character
	local worn = character and character:GetAttribute("Worn")
	if camera == nil or since == nil and type(worn) ~= "string" then
		return
	end
	if leg and legIn ~= camera then
		leg:destroy()
		leg = nil
	end
	local sleeves = leg or Sleeves.new(camera)
	leg, legIn = sleeves, camera
	if since == nil then
		if kicking then
			sleeves:shin(nil, camera.CFrame)
			kicking = false
		end
		if warm ~= worn then
			warm, warmTill = worn :: string, math.huge
		end
		if warmTill > 0 then
			sleeves:show("Left", nil, camera.CFrame)
			if os.clock() > warmTill then
				warmTill = 0
				sleeves:shin(nil, camera.CFrame)
			elseif sleeves:warm(camera.CFrame * SPECK) then
				warmTill = math.min(warmTill, os.clock() + WARMING)
			end
		end
		return
	end
	kicking = true
	local _, yaw = camera.CFrame:ToOrientation()
	local level = CFrame.new(camera.CFrame.Position) * CFrame.Angles(0, yaw, 0)
	sleeves:show("Left", nil, level)
	sleeves:show("Right", nil, level)
	sleeves:shin(KickPose.leg(since, farOff), level)
end

-- The boot instead of the hand. False when it can't get there.
local function kick(door: Model): boolean
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local leaf = door:FindFirstChild("Leaf") :: BasePart?
	local turn = door:GetAttribute("Turn")
	if root == nil or leaf == nil or type(turn) ~= "number" or math.abs(turn) >= Layout.ASIDE then
		return false
	end
	local far = Layout.far(leaf.CFrame, leaf.Size, root.Position)
	if far > Layout.KICK.REACH or FreeHand.kind() ~= nil or GunController.handsBusy() or not Mover.kick() then
		return false
	end
	farOff = far
	Net.event("DoorUse"):FireServer(door, "kick")
	return true
end

-- The hand gets there first, then the handle goes down and the door moves. A
-- key turns before that.
local function open(door: Model)
	local s = shown[door]
	local function ask()
		Net.event("DoorUse"):FireServer(door)
	end
	local leaf = door:FindFirstChild("Leaf") :: BasePart?
	local hinge = door:GetAttribute("Hinge")
	if leaf == nil or typeof(hinge) ~= "CFrame" then
		ask()
		return
	end
	local handle = handleOf(door, hinge, leaf)
	local key = keyFor(door)
	local kind = FreeHand.kind()
	if kind == "unlock" or kind == "push" then
		return -- the hand is on it already
	elseif key then
		DoorSounds.turnKey(door)
		FreeHand.reach("unlock", handle, key, ask)
		return
	end
	local locked = door:GetAttribute("Locked")
	if locked and s then
		s.triedAt = os.clock()
	end
	FreeHand.reach(if locked then "try" else "push", handle, nil, function()
		if s then
			s.pressed = os.clock()
		end
		if not locked and Input.held("interact") and FreeHand.kind() == "push" then
			ease(door)
		else
			ask()
		end
	end)
end

local function offer(): Interact.Offer?
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local view = workspace.CurrentCamera.CFrame
	if root == nil then
		return nil
	end
	local best: Model?, bestDot = nil, CONE
	for model in shown do
		local leaf = model:FindFirstChild("Leaf") :: BasePart?
		if leaf and not model:GetAttribute("Gate") and (leaf.Position - root.Position).Magnitude <= REACH then
			local dot = (leaf.Position - view.Position).Unit:Dot(view.LookVector)
			if dot > bestDot then
				best, bestDot = model, dot
			end
		end
	end
	if best == nil then
		return nil
	end
	local door = best
	return {
		text = words(door),
		use = function()
			local boot = if door:GetAttribute("Locked")
				then stubborn(door) and keyFor(door) == nil
				else Input.held("sprint")
			if boot and kick(door) then
				return
			end
			open(door)
		end,
	}
end

function Doors.start()
	for _, thing in CollectionService:GetTagged("Door") do
		add(thing)
	end
	CollectionService:GetInstanceAddedSignal("Door"):Connect(add)
	CollectionService:GetInstanceRemovedSignal("Door"):Connect(function(thing)
		shown[thing :: Model] = nil
	end)
	RunService.RenderStepped:Connect(step)
	RunService:BindToRenderStep("Kick", Enum.RenderPriority.Camera.Value + 2, drawLeg)
	Interact.onOffer(offer)
end

return Doors
