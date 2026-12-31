--!strict
-- Everything that comes out of a gun but the bullet: flash, light, smoke from
-- both ends, dust off the ground.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Brass = require("./Brass")
local Guns = require(ReplicatedStorage.Shared.Guns)
local Impacts = require(ReplicatedStorage.Shared.Effects.Impacts)
local Muzzle = require(ReplicatedStorage.Shared.Effects.Muzzle)
local Pool = require("./Pool")
local Recipes = require(ReplicatedStorage.Shared.Effects.Recipes)
local Size = require(ReplicatedStorage.Shared.Guns.Size)

local Shots = {}

local SMOKES = 0.3 -- heat from which a barrel smokes
-- Someone who aims has the flash right before their face: with all of its light
-- the face is a white patch.
local OTHERS = 0.4
local NEAR = 90 -- studs, how far off smoke and cases of others are drawn
local LOW = 6 -- studs above the ground at which a blast still raises dust
local DUSTY: { [string]: boolean } = { hit_soil = true, hit_turf = true, hit_stone = true }

-- The own gun: its flash has to stay on a muzzle that moves with the view.
type Own = { part: Part, flash: Pool.Spot, jets: { Pool.Spot }, barrel: Pool.Spot }
local own: Own? = nil
local folder: Instance

local function mine(): Own
	if own and own.part.Parent then
		return own
	end
	local part = Instance.new("Part")
	part.Name = "Muzzle"
	part.Anchored = true
	part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow = false, false, false, false
	part.Transparency = 1
	part.Size = Vector3.one * 0.05
	part.Parent = folder
	local jets = {}
	for i = 1, 3 do
		jets[i] = Pool.spot("jet", part)
	end
	local made: Own =
		{ part = part, flash = Pool.spot("flash", part), jets = jets, barrel = Pool.spot("barrel", part) }
	own = made
	return made
end

local function gases(blast: Muzzle.Blast, muzzle: CFrame, port: CFrame, ignore: { Instance })
	if (workspace:GetAttribute("Rain") or 0) == 0 and blast.dust > 0 then
		local params = RaycastParams.new()
		params.FilterDescendantsInstances = ignore
		local ground = workspace:Raycast(muzzle.Position + muzzle.LookVector, Vector3.new(0, -LOW, 0), params)
		if ground and DUSTY[Impacts.of(ground.Material.Name).recipe] then
			Pool.play(
				"groundBlast",
				CFrame.lookAt(ground.Position, ground.Position + ground.Normal, Vector3.xAxis),
				blast.dust * (1 - ground.Distance / LOW * 0.6)
			)
		end
	end
	Pool.play("muzzleSmoke", muzzle, blast.smoke)
	-- Up and out, the way the case goes.
	Pool.play(
		"portSmoke",
		CFrame.lookAt(port.Position, port.Position + port.RightVector + port.UpVector * 0.5),
		blast.port
	)
end

-- A shot from the gun in one's own hands.
function Shots.own(gun: Guns.Gun, muzzle: CFrame, port: CFrame, ignore: { Instance })
	local blast = Muzzle.blast(gun, math.random())
	local at = mine()
	at.part.CFrame = muzzle
	if blast.flash > 0 then
		Pool.fire(at.flash, blast.flash, nil, blast.lamp)
	elseif blast.lamp > 0 then
		Pool.light(at.flash, blast.lamp) -- no flame got out, but the gas glows
	end
	if blast.jets > 0 then
		for i, way in blast.ways do
			local jet = at.jets[i]
			jet.at.CFrame = CFrame.lookAt(Vector3.zero, way)
			Pool.fire(jet, blast.jets)
		end
	end
	gases(blast, muzzle, port, ignore)
end

-- A shot from someone else's gun, as the server told it. `by` holds the gun; nil
-- when their body isn't on this client.
function Shots.other(gun: Guns.Gun, by: Model?, origin: Vector3, direction: Vector3)
	if Pool.lost(origin) then
		return
	end
	-- The bullet comes from where they see the end of their barrel. Seen from
	-- outside it is somewhere else, because the gun is bigger (Guns/Size).
	local camera, mount = workspace.CurrentCamera, by and by:FindFirstChild("HeldGun") :: BasePart?
	local tip = mount and mount:FindFirstChild("Muzzle") :: Attachment?
	local from = if tip then tip.WorldPosition else origin
	local muzzle = CFrame.lookAt(from, from + direction)
	local blast = Muzzle.blast(gun, math.random())
	if blast.flash > 0 then
		Pool.play("flash", muzzle, blast.flash, nil, blast.lamp * OTHERS)
	end
	if blast.jets > 0 then
		for _, way in blast.ways do
			Pool.play("jet", CFrame.lookAt(from, muzzle * way), blast.jets)
		end
	end
	if by == nil or mount == nil or (camera.CFrame.Position - origin).Magnitude > NEAR then
		return
	end
	local port = mount.CFrame * CFrame.new(Size.gun(gun).rig.points.Port)
	gases(blast, muzzle, port, { by })
	if gun.action == "self" and gun.reload ~= "cylinder" and gun.reload ~= "breakOpen" then
		Brass.throw(gun.caliber, port, mount.AssemblyLinearVelocity, { by })
	end
end

-- Called every frame with the muzzle of the own gun: thin smoke off a hot
-- barrel, thicker the hotter it is. Nil when there's no gun.
function Shots.barrel(at: CFrame?, heat: number)
	local rate = math.clamp((heat - SMOKES) / (1 - SMOKES), 0, 1)
	if own == nil and (at == nil or rate == 0) then
		return
	end
	local gun = mine()
	if at then
		gun.part.CFrame = at
		gun.barrel.at.WorldCFrame = CFrame.lookAt(at.Position, at.Position + Vector3.yAxis, Vector3.xAxis)
	end
	local emitter = gun.barrel.emitters[1]
	emitter.Rate = Recipes.barrel.puffs[1].count * rate
	emitter.Enabled = at ~= nil and rate > 0
end

function Shots.start(parent: Instance)
	folder = parent
end

return Shots
