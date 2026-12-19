--!strict
-- Item-use animations for meds, food and drink (timing and poses: UseAnim).
--
-- Local player: when the server starts a use (ActionProgress with an
-- animation kind), the gun drops out of view (Viewmodel.setLowered), bare
-- arms in the uniform come up holding the item's prop and work it for
-- exactly the server-approved time. UseAnims.cancel tells the server
-- (CancelAction) and drops the hands; the server applies the item only if
-- the whole time passed without a cancel.
--
-- Other players: their character's "Using" / "UseProp" / "UseTime" /
-- "UseStart" attributes (set by ItemUse) drive a pose of the arm joints and a
-- prop welded to the hand, all built locally.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Net = require(ReplicatedStorage.Shared.Net)
local UseAnim = require(ReplicatedStorage.Shared.UseAnim)
local UseProps = require(script.Parent.UseProps)
local Viewmodel = require(script.Parent.Viewmodel)

local UseAnims = {}

-- The server ending a use this much before its time means it was cancelled
-- there (death, damage rules, a cancel from another key).
local EARLY_END = 0.2

type Current = {
	kind: UseAnim.Kind,
	duration: number,
	started: number,
	cancelledAt: number?,
	arms: Viewmodel.Arms,
	prop: UseProps.Prop,
	propVisible: boolean?,
}

type Remote = {
	kind: UseAnim.Kind,
	propName: UseAnim.Prop,
	start: number,
	duration: number,
	prop: UseProps.Prop?,
	hidden: { BasePart },
}

local current: Current? = nil
local remotes: { [Model]: Remote } = {}
local started = false

local function twist(h: UseAnim.Hand): CFrame
	return CFrame.Angles(h.tilt, 0, h.roll)
end

local function clearLocal()
	local c = current
	current = nil
	if c ~= nil then
		c.arms:destroy()
		c.prop.model:Destroy()
	end
	Viewmodel.setLowered(0)
end

-- The server started a use: `kind` and `propName` from UseAnim, `seconds` its
-- approved duration. Anything malformed just clears the animation.
function UseAnims.begin(kind: unknown, propName: unknown, seconds: unknown)
	clearLocal()
	if
		not UseAnim.isKind(kind)
		or not UseAnim.isProp(propName)
		or type(seconds) ~= "number"
		or seconds <= 0
	then
		return
	end
	local arms = Viewmodel.newArms()
	local prop = UseProps.build((propName :: any) :: UseAnim.Prop)
	prop.model.Parent = arms.model
	current = {
		kind = (kind :: any) :: UseAnim.Kind,
		duration = seconds,
		started = os.clock(),
		cancelledAt = nil,
		arms = arms,
		prop = prop,
	}
end

-- The server ended the current action (done or cancelled).
function UseAnims.ended()
	local c = current
	if c == nil or c.cancelledAt ~= nil then
		return
	end
	local elapsed = os.clock() - c.started
	if elapsed < c.duration - EARLY_END then
		c.cancelledAt = elapsed
	end
	-- Otherwise the hands finish going down on their own.
end

-- Cancels the use in hand (on the server too). Returns whether there was one
-- (a press that arrives during the drop after a cancel is swallowed too).
function UseAnims.cancel(): boolean
	local c = current
	if c == nil then
		return false
	end
	if c.cancelledAt ~= nil then
		return true
	end
	local elapsed = os.clock() - c.started
	if not UseAnim.canCancel(elapsed, c.duration) then
		return false
	end
	c.cancelledAt = elapsed
	Net.send("CancelAction")
	return true
end

-- True while an item is in the hands and not yet cancelled.
function UseAnims.isActive(): boolean
	local c = current
	return c ~= nil and c.cancelledAt == nil
end

-- Raid over: drop everything at once.
function UseAnims.stop()
	clearLocal()
end

local function renderLocal()
	local c = current
	local camera = Workspace.CurrentCamera
	if c == nil or camera == nil then
		return
	end
	local elapsed = os.clock() - c.started
	if UseAnim.finished(elapsed, c.duration, c.cancelledAt) then
		clearLocal()
		return
	end
	local pose = UseAnim.pose(c.kind, elapsed, c.duration, c.cancelledAt)
	Viewmodel.setLowered(UseAnim.gunLowered(pose.presence))
	local character = Players.LocalPlayer.Character
	local head = character and character:FindFirstChild("Head") :: BasePart?
	local firstPerson = head ~= nil and (camera.CFrame.Position - head.Position).Magnitude < 4
	local visible = firstPerson and pose.presence > 0
	local r, l = pose.right, pose.left
	local rightHand, leftHand = c.arms:render(
		camera.CFrame,
		Vector3.new(r.x, r.y, r.z),
		Vector3.new(l.x, l.y, l.z),
		twist(r),
		twist(l),
		visible
	)
	UseProps.place(c.prop, if UseAnim.PROP_HAND[c.kind] == "right" then rightHand else leftHand)
	if c.propVisible ~= visible then
		c.propVisible = visible
		UseProps.setVisible(c.prop, visible)
	end
end

-- Third person ------------------------------------------------------------------

local JOINTS = {
	{ part = "RightUpperArm", motor = "RightShoulder", key = "rightShoulder" },
	{ part = "RightLowerArm", motor = "RightElbow", key = "rightElbow" },
	{ part = "LeftUpperArm", motor = "LeftShoulder", key = "leftShoulder" },
	{ part = "LeftLowerArm", motor = "LeftElbow", key = "leftElbow" },
}

local function motor(character: Model, partName: string, motorName: string): Motor6D?
	local part = character:FindFirstChild(partName)
	local m = part and part:FindFirstChild(motorName)
	return if m ~= nil and m:IsA("Motor6D") then m else nil
end

local function removeRemote(character: Model, r: Remote)
	remotes[character] = nil
	local prop = r.prop
	if prop ~= nil then
		prop.model:Destroy()
	end
	for _, p in r.hidden do
		p.LocalTransparencyModifier = 0
	end
	for _, j in JOINTS do
		local m = motor(character, j.part, j.motor)
		if m ~= nil then
			m.Transform = CFrame.identity
		end
	end
end

local function addRemote(
	character: Model,
	kind: UseAnim.Kind,
	propName: UseAnim.Prop,
	start: number,
	duration: number
)
	local r: Remote = {
		kind = kind,
		propName = propName,
		start = start,
		duration = duration,
		prop = nil,
		hidden = {},
	}
	local handName = if UseAnim.PROP_HAND[kind] == "right" then "RightHand" else "LeftHand"
	local hand = character:FindFirstChild(handName)
	if hand ~= nil and hand:IsA("BasePart") then
		local prop = UseProps.build(propName)
		UseProps.attach(prop, hand)
		r.prop = prop
	end
	-- The slung or held gun hides while the hands are busy.
	local visual = character:FindFirstChild("WeaponVisual")
	if visual ~= nil then
		local list: { Instance } = if visual:IsA("BasePart") then { visual } else visual:GetDescendants()
		for _, d in list do
			if d:IsA("BasePart") then
				d.LocalTransparencyModifier = 1
				table.insert(r.hidden, d)
			end
		end
	end
	remotes[character] = r
end

-- Runs after the Animator steps (PreSimulation), so the pose overrides the
-- arms of whatever animation is playing.
local function stepRemotes()
	local me = Players.LocalPlayer
	local now = Workspace:GetServerTimeNow()
	local seen: { [Model]: boolean } = {}
	for _, player in Players:GetPlayers() do
		local character = player.Character
		if player == me or character == nil then
			continue
		end
		local kind = character:GetAttribute("Using")
		local propName = character:GetAttribute("UseProp")
		local duration = character:GetAttribute("UseTime")
		local start = character:GetAttribute("UseStart")
		local r = remotes[character]
		if
			UseAnim.isKind(kind)
			and UseAnim.isProp(propName)
			and type(duration) == "number"
			and type(start) == "number"
			and duration > 0
		then
			if r == nil or r.kind ~= kind or r.start ~= start then
				if r ~= nil then
					removeRemote(character, r)
				end
				addRemote(
					character,
					(kind :: any) :: UseAnim.Kind,
					(propName :: any) :: UseAnim.Prop,
					start,
					duration
				)
				r = remotes[character]
			end
		elseif r ~= nil then
			removeRemote(character, r)
			r = nil
		end
		if r ~= nil then
			seen[character] = true
			local body = UseAnim.bodyPose(r.kind, now - r.start, r.duration) :: { [string]: UseAnim.Angles }
			for _, j in JOINTS do
				local m = motor(character, j.part, j.motor)
				local a = body[j.key]
				if m ~= nil and a ~= nil then
					m.Transform = CFrame.Angles(a.x, a.y, a.z)
				end
			end
		end
	end
	for character, r in remotes do
		if not seen[character] then
			removeRemote(character, r)
		end
	end
end

function UseAnims.start()
	if started then
		return
	end
	started = true
	-- After the weapon (Camera + 1), which applies recoil to the camera.
	RunService:BindToRenderStep("GreylineUseAnims", Enum.RenderPriority.Camera.Value + 2, renderLocal)
	RunService.PreSimulation:Connect(stepRemotes)
end

return UseAnims
