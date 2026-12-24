--!strict
-- Moves the arms of everybody else: throwing, swinging, treating wounds and
-- changing magazines. The server only says what is going on, in the character's
-- `Act` and `Reloading` attributes; the motion itself is made on each screen.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local ActPose = require(ReplicatedStorage.Shared.View.ActPose)
local CarryPose = require(ReplicatedStorage.Shared.View.CarryPose)
local Grenades = require(ReplicatedStorage.Shared.Grenades)
local GunSoundList = require(ReplicatedStorage.Shared.Guns.Sounds)
local Guns = require(ReplicatedStorage.Shared.Guns)
local HandPose = require(ReplicatedStorage.Shared.View.HandPose)
local HandSounds = require(ReplicatedStorage.Shared.HandSounds)
local ItemView = require("./ItemView")
local Items = require(ReplicatedStorage.Shared.Items)
local Melee = require(ReplicatedStorage.Shared.Melee)
local Reloads = require(ReplicatedStorage.Shared.View.Reloads)
local Sfx = require("./Sfx")
local Using = require(ReplicatedStorage.Shared.Health.Using)

local Acts = {}

local BLEND = 0.15 -- seconds for the hands to leave the gun or come back
local FAR = 400 -- studs; nobody sees arms move beyond this
local HEARD = 60
local RING_OFF = HandPose.RING_OFF * ActPose.PULL -- seconds

-- Where two parts meet, in the space of `part`. Read from the attachments, as
-- the joints themselves can be exchanged while a body is new (server/Rig).
local function place(character: Model, part: string, joint: string): Vector3
	local body = character:WaitForChild(part) :: Instance
	return (body:WaitForChild(`{joint}RigAttachment`) :: Attachment).Position
end

type Side = { shoulder: Vector3, target: Attachment, control: IKControl, hand: BasePart, weight: number }
type Actor = {
	character: Model,
	chest: BasePart,
	middle: Vector3, -- between the shoulders, in chest space
	arm: number,
	left: Side,
	right: Side,
	verb: string?,
	id: string,
	since: number,
	item: ItemView.ItemView?,
	reloadAt: number?,
	reloadTime: number,
	quiet: (() -> ())?,
	hidden: BasePart?,
}

local actors: { [Model]: Actor } = {}

local function side(character: Model, name: string, chest: BasePart): Side
	local upper = character:WaitForChild(`{name}UpperArm`) :: BasePart
	local hand = character:WaitForChild(`{name}Hand`) :: BasePart
	local target = Instance.new("Attachment")
	target.Name = `{name}Act`
	target.Parent = chest
	local control = Instance.new("IKControl")
	control.Name = `{name}Act`
	control.Type = Enum.IKControlType.Position
	control.ChainRoot = upper
	control.EndEffector = hand
	control.Target = target
	control.Priority = 10 -- over the hands on the gun
	control.SmoothTime = 0.03
	control.Weight = 0
	control.Enabled = false
	control.Parent = character:WaitForChild("Humanoid")
	local shoulder = place(character, "UpperTorso", `{name}Shoulder`)
	return { shoulder = shoulder, target = target, control = control, hand = hand, weight = 0 }
end

local function putAway(a: Actor)
	if a.item then
		a.item:destroy()
		a.item = nil
	end
	if a.quiet then
		a.quiet()
		a.quiet = nil
	end
end

local function begin(a: Actor)
	local act = a.character:GetAttribute("Act")
	local words = if type(act) == "string" then string.split(act, " ") else {}
	local verb, id = words[1], words[2]
	local at = a.right.hand.Position
	a.since = os.clock()
	if verb == "throw" or verb == "toss" then
		a.verb = verb -- the grenade is still in the hand
		Sfx.at(HandSounds.swing_light, at, 0.3, HEARD)
		return
	end
	putAway(a)
	a.verb = verb
	if id == nil then
		return
	end
	a.id = id
	a.item = ItemView.world(id)
	if verb == "treat" then
		a.quiet = Sfx.at((HandSounds :: any)[Using.get(id).sound], at, 0.6, HEARD)
	elseif verb == "swing" then
		Sfx.at(HandSounds.swing_light, at, 0.5, HEARD)
	elseif verb == "heavy" then
		Sfx.at(HandSounds.swing_heavy, at, 0.6, HEARD)
	elseif verb == "pull" then
		task.delay(RING_OFF, function()
			if a.verb == "pull" and actors[a.character] == a then
				Sfx.at(HandSounds.pin, a.right.hand.Position, 0.6, HEARD)
			end
		end)
	end
end

local function reloads(a: Actor)
	local on = a.character:GetAttribute("Reloading") == true
	a.reloadAt = if on then os.clock() else nil
	local id = a.character:GetAttribute("Holding")
	local def = if type(id) == "string" then Items.get(id) else nil
	local gun = if def and def.gun then Guns.get(def.gun) else nil
	a.reloadTime = if gun then gun.reloadTime.loaded or gun.reloadTime.round else 2
	if not on or gun == nil then
		return
	end
	local started = a.reloadAt
	-- Of a gun loaded one at a time they hear the first round go in.
	local kind: Guns.ReloadKind = if gun.reloadTime.loaded then "loaded" else "round"
	local length = gun.reloadTime[kind]
	for _, sound in Reloads[gun.reload][kind].sounds do
		task.delay(GunSoundList.starts(gun.sounds, sound, length), function()
			-- Not when it was cut short, or they fell.
			if a.reloadAt == started and actors[a.character] == a then
				local takes = GunSoundList.part(gun.sounds, sound.name :: any)
				Sfx.at(takes, a.chest.Position, 0.5, HEARD)
			end
		end)
	end
end

-- The pose for right now, and nil once there is nothing to do.
local function poseOf(a: Actor, now: number): ActPose.Pose?
	local since, verb = now - a.since, a.verb
	if verb == "pull" then
		if since > RING_OFF and a.item then
			a.item:hide("Item_Ring")
			a.item:hide("Item_Clip")
		end
		return ActPose.pull(since)
	elseif verb == "throw" or verb == "toss" then
		return if since < ActPose.THROW then ActPose.throw(since, verb == "toss") else nil
	elseif verb == "swing" or verb == "heavy" then
		local weapon = Melee.get(a.id)
		if weapon == nil then
			return nil
		end
		local attack = if verb == "heavy" then weapon.heavy else weapon.quick
		return if since < attack.time
			then ActPose.swing(attack.move, since / attack.time, if weapon.twoHands then 0.55 else nil)
			else nil
	elseif verb == "ready" then
		local weapon = Melee.get(a.id)
		return if weapon
			then ActPose.swing(weapon.quick.move, 0, if weapon.twoHands then 0.55 else nil)
			else nil
	elseif verb == "treat" then
		return ActPose.use(Using.get(a.id).move, since)
	elseif verb == "yield" then
		return ActPose.yield(since)
	end
	return nil
end

-- Moves one hand, or lets go of it bit by bit.
local function reach(s: Side, arm: number, point: Vector3?, dt: number)
	if point then
		s.target.Position = ActPose.within(s.shoulder, arm, point)
	end
	s.weight = math.clamp(s.weight + (if point then dt else -dt) / BLEND, 0, 1)
	s.control.Enabled = s.weight > 0
	s.control.Weight = s.weight
end

-- The magazine leaves the gun together with the hand.
local function magazine(a: Actor, gun: Instance?, inGun: boolean)
	local part = gun and gun:FindFirstChild("Magazine", true)
	if part and part:IsA("BasePart") then
		part.LocalTransparencyModifier = if inGun then 0 else 1
		a.hidden = part
	elseif a.hidden then
		a.hidden = nil
	end
end

-- Puts the item into the real hand, so it can't come loose from it.
local function carry(a: Actor, item: ItemView.ItemView, pose: ActPose.Pose, look: CFrame)
	local turn = pose.item
	if turn == nil then
		item:place(CFrame.new(0, -5000, 0))
		return
	end
	local hand = if pose.bag then a.left.hand else a.right.hand
	local palm = hand.CFrame * Vector3.new(0, -hand.Size.Y / 2, 0)
	local size = item:size()
	local weapon, grenade = Melee.get(a.id), Grenades.get(a.id)
	local held = Vector3.new(0, size.Y / 2, 0)
	if weapon then
		held = weapon.points.grip
	elseif grenade then
		held = Vector3.new(0, grenade.middle, 0)
	elseif pose.bag then
		held = Vector3.zero
	end
	item:place(CFrame.new(palm) * look.Rotation * turn * CFrame.new(-held))
end

local function step(a: Actor, now: number, dt: number)
	local gun = a.character:FindFirstChild("HeldGun") :: BasePart?
	-- With a gun the chest is turned side on, so the arms work turned back.
	local look = CFrame.new(a.middle) * CFrame.Angles(0, if gun then math.rad(CarryPose.TURN) else 0, 0)
	local pose = poseOf(a, now)
	local right: Vector3?, left: Vector3? = nil, nil
	if pose then
		right = if pose.right then look * pose.right else nil
		left = if pose.left then look * pose.left else nil
		if a.item then
			carry(a, a.item, pose, a.chest.CFrame * look)
		end
	elseif a.item then
		putAway(a)
	end
	local reloadAt = a.reloadAt
	if pose == nil and reloadAt and gun then
		local progress = math.min(1, (now - reloadAt) / a.reloadTime)
		local away, inGun = ActPose.reload(progress)
		local support = gun:FindFirstChild("SupportHand") :: Attachment?
		if support then
			local onGun = a.chest.CFrame:PointToObjectSpace(support.WorldPosition)
			left = onGun:Lerp(look * ActPose.VEST, away)
		end
		magazine(a, gun, inGun)
	elseif a.hidden then
		magazine(a, gun, true)
		a.hidden = nil
	end
	reach(a.right, a.arm, right, dt)
	reach(a.left, a.arm, left, dt)
end

local function add(character: Model)
	if actors[character] or character == Players.LocalPlayer.Character then
		return
	end
	local chest = character:WaitForChild("UpperTorso", 10)
	if chest == nil or not chest:IsA("BasePart") or character.Parent == nil then
		return
	end
	local function long(part: string, from: string, to: string): number
		return (place(character, part, to) - place(character, part, from)).Magnitude
	end
	local arm = long("RightUpperArm", "RightShoulder", "RightElbow")
		+ long("RightLowerArm", "RightElbow", "RightWrist")
		+ place(character, "RightHand", "RightWrist").Magnitude
	local left, right = side(character, "Left", chest), side(character, "Right", chest)
	local a: Actor = {
		character = character,
		chest = chest,
		middle = (left.shoulder + right.shoulder) / 2,
		arm = arm,
		left = left,
		right = right,
		verb = nil,
		id = "",
		since = 0,
		item = nil,
		reloadAt = nil,
		reloadTime = 2,
		quiet = nil,
		hidden = nil,
	}
	actors[character] = a
	character:GetAttributeChangedSignal("Act"):Connect(function()
		begin(a)
	end)
	character:GetAttributeChangedSignal("Reloading"):Connect(function()
		reloads(a)
	end)
	local function gone()
		if actors[character] == a then
			actors[character] = nil
			putAway(a)
			for _, s in { a.left, a.right } do
				s.control:Destroy()
				s.target:Destroy()
			end
		end
	end
	character.Destroying:Once(gone)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.Died:Once(gone)
	end
	begin(a)
	reloads(a)
end

function Acts.start()
	local function watch(player: Player)
		if player == Players.LocalPlayer then
			return
		end
		player.CharacterAdded:Connect(add)
		if player.Character then
			task.spawn(add, player.Character)
		end
	end
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	-- Enemies are plain models in the world.
	local function enemy(thing: Instance)
		if thing:IsA("Model") and thing:GetAttribute("Enemy") then
			task.spawn(add, thing)
		end
	end
	workspace.DescendantAdded:Connect(enemy)
	for _, thing in workspace:GetDescendants() do
		enemy(thing)
	end
	RunService.PreAnimation:Connect(function(dt)
		local camera = workspace.CurrentCamera
		if camera == nil then
			return
		end
		local now, eye = os.clock(), camera.CFrame.Position
		for _, a in actors do
			if (a.chest.Position - eye).Magnitude < FAR then
				step(a, now, dt)
			end
		end
	end)
end

return Acts
