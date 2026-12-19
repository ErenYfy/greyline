--!strict
-- Builds the NPC rig: a plain R15 body from a blank HumanoidDescription, then
-- coloured parts for a muted faction outfit (jacket, trousers, boots, skin),
-- simple vest and helmet shells when the NPC wears armor, and a stand-in
-- weapon welded to the right hand (like Combat's player visual). Drifters
-- also wear an uploaded uniform texture (Wear.luau). Cosmetic parts don't collide and can't be hit by raycasts, so
-- bullets always land on a real hitbox.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GearLook = require(ReplicatedStorage.Shared.GearLook)
local Wear = require(ReplicatedStorage.Shared.Wear)
local WearMesh = require(ReplicatedStorage.Shared.WearMesh)

export type Body = { model: Model, humanoid: Humanoid, root: BasePart, head: BasePart }

export type BuildSpec = {
	kind: "drifter" | "foreman" | "guard",
	faction: "drifter" | "yard",
	hasArmor: boolean,
	hasHelmet: boolean,
	seed: number,
	-- Worn gear and cosmetic layers (GearLook). When given, it replaces the
	-- plain vest and helmet shells.
	gear: GearLook.Loadout?,
}

type Outfit = { jacket: { Color3 }, trousers: { Color3 }, boots: Color3, vest: Color3, accent: Color3? }

local NpcBody = {}

-- Default R15 animation ids that ship with Roblox (no custom assets). Played on
-- the server-side Animator so clients see NPCs walk instead of gliding.
local USE_DEFAULT_ANIMATIONS = true
local ANIM_IDLE = "rbxassetid://507766388"
local ANIM_WALK = "rbxassetid://507777826"
local ANIM_RUN = "rbxassetid://507767714"

local SKIN: { Color3 } = {
	Color3.fromRGB(224, 190, 160),
	Color3.fromRGB(196, 150, 116),
	Color3.fromRGB(150, 106, 78),
	Color3.fromRGB(104, 72, 54),
}

-- Muted, original palettes: drifters in mismatched field drab; the yard crew in
-- faded work blue with an ochre vest; the foreman darker with a rust accent.
local OUTFITS: { [string]: Outfit } = {
	drifter = {
		jacket = {
			Color3.fromRGB(86, 90, 70),
			Color3.fromRGB(104, 92, 74),
			Color3.fromRGB(72, 76, 78),
			Color3.fromRGB(96, 84, 62),
		},
		trousers = { Color3.fromRGB(58, 60, 56), Color3.fromRGB(78, 72, 60), Color3.fromRGB(64, 66, 72) },
		boots = Color3.fromRGB(44, 38, 34),
		vest = Color3.fromRGB(70, 74, 60),
		accent = nil,
	},
	guard = {
		jacket = { Color3.fromRGB(62, 74, 92), Color3.fromRGB(56, 66, 82) },
		trousers = { Color3.fromRGB(48, 52, 60) },
		boots = Color3.fromRGB(36, 34, 32),
		vest = Color3.fromRGB(150, 118, 56),
		accent = Color3.fromRGB(176, 140, 64),
	},
	foreman = {
		jacket = { Color3.fromRGB(46, 50, 58) },
		trousers = { Color3.fromRGB(40, 42, 46) },
		boots = Color3.fromRGB(30, 28, 26),
		vest = Color3.fromRGB(58, 60, 62),
		accent = Color3.fromRGB(140, 72, 44),
	},
}

local NAMES: { [string]: string } = { drifter = "Drifter", foreman = "The Foreman", guard = "Yard Crew" }

local JACKET_PARTS = {
	"UpperTorso",
	"LowerTorso",
	"LeftUpperArm",
	"LeftLowerArm",
	"RightUpperArm",
	"RightLowerArm",
}
local SKIN_PARTS = { "Head", "LeftHand", "RightHand" }
local TROUSER_PARTS = { "LeftUpperLeg", "LeftLowerLeg", "RightUpperLeg", "RightLowerLeg" }
local BOOT_PARTS = { "LeftFoot", "RightFoot" }

local function pick<T>(list: { T }, seed: number): T
	return list[(seed - 1) % #list + 1]
end

local function paint(model: Model, names: { string }, color: Color3)
	for _, name in names do
		local p = model:FindFirstChild(name)
		if p ~= nil and p:IsA("BasePart") then
			p.Color = color
		end
	end
end

-- A non-colliding, non-queryable shell welded to `to`.
local function shell(
	model: Model,
	name: string,
	to: BasePart,
	size: Vector3,
	offset: CFrame,
	color: Color3,
	material: Enum.Material
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = material
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Massless = true
	p.CFrame = to.CFrame * offset
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = to
	weld.Part1 = p
	weld.Parent = p
	p.Parent = model
	return p
end

local function playAnimations(humanoid: Humanoid)
	local animator = humanoid:FindFirstChildOfClass("Animator")
	if animator == nil then
		animator = Instance.new("Animator")
		animator.Parent = humanoid
	end
	local function load(id: string, priority: Enum.AnimationPriority): AnimationTrack
		local anim = Instance.new("Animation")
		anim.AnimationId = id
		local track = (animator :: Animator):LoadAnimation(anim)
		track.Priority = priority
		track.Looped = true
		return track
	end
	local idle = load(ANIM_IDLE, Enum.AnimationPriority.Idle)
	local walk = load(ANIM_WALK, Enum.AnimationPriority.Movement)
	local run = load(ANIM_RUN, Enum.AnimationPriority.Movement)
	idle:Play()
	local current: AnimationTrack? = nil
	humanoid.Running:Connect(function(speed: number)
		local want: AnimationTrack? = if speed > 14 then run elseif speed > 0.5 then walk else nil
		if want ~= current then
			if current ~= nil then
				current:Stop(0.2)
			end
			if want ~= nil then
				want:Play(0.2)
			end
			current = want
		end
		if want ~= nil then
			want:AdjustSpeed(if want == run then speed / 16 else speed / 10)
		end
	end)
	humanoid.Died:Connect(function()
		idle:Stop()
		if current ~= nil then
			current:Stop()
		end
	end)
end

function NpcBody.build(spec: BuildSpec): Body
	local desc = Instance.new("HumanoidDescription")
	local model = Players:CreateHumanoidModelFromDescription(desc, Enum.HumanoidRigType.R15)
	model.Name = NAMES[spec.kind] or "Drifter"
	local humanoid = model:FindFirstChildOfClass("Humanoid") :: Humanoid
	local root = model:FindFirstChild("HumanoidRootPart") :: BasePart
	local head = model:FindFirstChild("Head") :: BasePart
	assert(humanoid ~= nil and root ~= nil and head ~= nil, "NPC rig is missing parts")
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	humanoid.BreakJointsOnDeath = false
	humanoid.RequiresNeck = false
	humanoid.MaxHealth = 100
	humanoid.Health = 100
	humanoid.WalkSpeed = 10

	-- Colour the parts directly; BodyColors would overwrite them.
	local colors = model:FindFirstChildOfClass("BodyColors")
	if colors ~= nil then
		colors:Destroy()
	end
	local face = head:FindFirstChildOfClass("Decal")
	if face ~= nil then
		face:Destroy()
	end
	local outfit = OUTFITS[spec.kind] or OUTFITS.drifter
	local seed = math.max(1, spec.seed)
	paint(model, SKIN_PARTS, pick(SKIN, seed))
	paint(model, JACKET_PARTS, pick(outfit.jacket, seed + 1))
	paint(model, TROUSER_PARTS, pick(outfit.trousers, seed + 2))
	paint(model, BOOT_PARTS, outfit.boots)
	for _, child in model:GetDescendants() do
		if child:IsA("BasePart") then
			child.Material = if child.Name == "Head" or string.find(child.Name, "Hand") ~= nil
				then Enum.Material.SmoothPlastic
				else Enum.Material.Fabric
		end
	end

	-- Drifters wear one of the uniform textures over the painted body.
	if spec.kind == "drifter" then
		local look = pick(Wear.DRIFTER, seed + 3)
		Wear.dress(model, look)
		if look.id ~= nil then
			WearMesh.apply(model, look.id)
		end
	end

	local torso = model:FindFirstChild("UpperTorso") :: BasePart?
	if spec.gear ~= nil then
		GearLook.apply(model, spec.gear)
	elseif spec.hasArmor and torso ~= nil then
		local vest = shell(
			model,
			"VestVisual",
			torso,
			torso.Size + Vector3.new(0.3, -0.2, 0.3),
			CFrame.new(0, -0.05, 0),
			outfit.vest,
			Enum.Material.Fabric
		)
		local accent = outfit.accent
		if accent ~= nil then
			shell(
				model,
				"VestBand",
				vest,
				Vector3.new(vest.Size.X + 0.05, 0.25, vest.Size.Z + 0.05),
				CFrame.new(0, 0.2, 0),
				accent,
				Enum.Material.SmoothPlastic
			)
		end
	elseif torso ~= nil and spec.kind == "guard" then
		-- Unarmored yard crew still wear the hi-vis band.
		shell(
			model,
			"VestBand",
			torso,
			Vector3.new(torso.Size.X + 0.1, 0.25, torso.Size.Z + 0.1),
			CFrame.new(0, 0.1, 0),
			outfit.vest,
			Enum.Material.SmoothPlastic
		)
	end
	if spec.hasHelmet and spec.gear == nil then
		shell(
			model,
			"HelmetVisual",
			head,
			Vector3.new(head.Size.X + 0.25, head.Size.Y * 0.55, head.Size.Z + 0.25),
			CFrame.new(0, head.Size.Y * 0.3, 0.02),
			if spec.kind == "drifter" then Color3.fromRGB(70, 72, 64) else Color3.fromRGB(52, 54, 56),
			Enum.Material.Metal
		)
	end

	if USE_DEFAULT_ANIMATIONS then
		local ok, err = pcall(playAnimations, humanoid)
		if not ok then
			warn(`[NpcBody] animations unavailable: {err}`)
		end
	end
	return { model = model, humanoid = humanoid, root = root, head = head }
end

-- Physics for NPCs runs on the server (never handed to a nearby client).
function NpcBody.claimServerOwnership(model: Model)
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") and not d.Anchored and d:CanSetNetworkOwnership() then
			d:SetNetworkOwner(nil)
		end
	end
end

-- Stand-in weapon in the right hand: "long" (rifle/shotgun), "short" (pistol) or nil to remove.
function NpcBody.setWeaponVisual(model: Model, size: ("long" | "short")?)
	local old = model:FindFirstChild("WeaponVisual")
	if old ~= nil then
		old:Destroy()
	end
	local hand = model:FindFirstChild("RightHand") :: BasePart?
	if size == nil or hand == nil then
		return
	end
	local length = if size == "long" then Vector3.new(0.35, 0.6, 3.4) else Vector3.new(0.3, 0.55, 1.1)
	shell(
		model,
		"WeaponVisual",
		hand,
		length,
		CFrame.new(0, -0.2, -length.Z / 2 + 0.4),
		Color3.fromRGB(38, 40, 38),
		Enum.Material.Metal
	)
end

return NpcBody
