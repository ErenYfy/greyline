--!strict
-- Empty cases that fly out, fall and lie there until they are needed again.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Cases = require(ReplicatedStorage.Shared.Effects.Cases)
local Sfx = require("../Sfx")
local Sounds = require(ReplicatedStorage.Shared.Sounds)
local WorldSounds = require(ReplicatedStorage.Shared.WorldSounds)
local Speed = require("../Speed")

local Brass = {}

local FALL = 0.5 -- seconds until it reaches the ground
local DROP = 12 -- studs to look for that ground
local STILL = 3 -- seconds, by then it has stopped rolling
local BRASS = Color3.fromRGB(150, 112, 56)
local STEEL = Color3.fromRGB(104, 100, 82)
local HULL = Color3.fromRGB(150, 34, 26)

-- A bottlenecked case is narrower where the bullet sat: a slim piece out of a body
-- that is that much shorter.
local NECK, SLIM = 0.24, 0.66
local LONG = 0.12 -- studs from which a case has one
local OWN = 0.75 -- right next to the eye a real sized one hides too much

type Shell = { body: Part, foot: Part, weld: Weld, turn: number }

local shells: { Shell } = {}
local turn = 0
local folder: Instance

local function piece(name: string): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Shape = Enum.PartType.Cylinder
	part.CanTouch, part.CanQuery, part.CastShadow = false, false, false
	part.CollisionGroup = "Debris"
	return part
end

local function new(): Shell
	local body, foot = piece("Case"), piece("Foot")
	foot.CanCollide, foot.Massless = false, true
	foot.Color, foot.Material = BRASS, Enum.Material.Metal
	local weld = Instance.new("Weld")
	weld.Part0, weld.Part1 = body, foot
	weld.Parent = foot
	foot.Parent = body
	body.Parent = folder
	return { body = body, foot = foot, weld = weld, turn = 0 }
end

local function lands(from: Vector3, ignore: { Instance })
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = ignore
	local ground = workspace:Raycast(from, Vector3.new(0, -DROP, 0), params)
	if ground then
		Sfx.at(Sounds.takes(WorldSounds.case(ground.Material.Name)), ground.Position, 0.12, 25)
	end
end

-- The second piece: the brass foot of a shell, or the neck of a rifle case.
local function shellFoot(long: number, wide: number, hull: boolean): { size: Vector3, at: CFrame }
	if hull then
		return {
			size = Vector3.new(long * 0.26, wide * 1.06, wide * 1.06),
			at = CFrame.new(-long * 0.37, 0, 0),
		}
	end
	return { size = Vector3.new(long * NECK, wide * SLIM, wide * SLIM), at = CFrame.new(long / 2, 0, 0) }
end

-- Makes one look like a case of this caliber. The mouth points along the body's X.
local function dress(shell: Shell, caliber: string, share: number): Cases.Case
	local case = Cases.of(caliber)
	local long, wide = case.long * share, case.wide * share
	local necked = not case.hull and case.long > LONG
	local foot = shellFoot(long, wide, case.hull)
	local body = shell.body
	body.Size = Vector3.new(if necked then long * (1 - NECK) else long, wide, wide)
	body.Color = if case.hull then HULL elseif case.steel then STEEL else BRASS
	body.Material = if case.hull then Enum.Material.Plastic else Enum.Material.Metal
	shell.foot.Transparency = if case.hull or necked then 0 else 1
	shell.foot.Color = if necked then body.Color else BRASS
	shell.foot.Size, shell.weld.C0 = foot.size, foot.at
	return case
end

local MOUTH = CFrame.Angles(0, math.pi / 2, 0) -- pointing ahead, like it lay in the chamber

local caught: { Shell } = {}

-- What is stuck in the port of the gun in the hands, every frame. Mouths ahead.
function Brass.caught(caliber: string, places: { CFrame })
	for i = 1, math.max(#caught, #places) do
		local at, shell = places[i], caught[i]
		if at and (shell == nil or shell.body.Parent == nil) then
			shell = new()
			shell.body.Anchored, shell.body.CanCollide = true, false
			dress(shell, caliber, 1)
			caught[i] = shell
		end
		if at then
			shell.body.CFrame = at * MOUTH
		elseif shell then
			shell.body:Destroy()
			caught[i] = nil :: any
		end
	end
end

-- Throws one out of `port`, whose right side is the way it goes. `carrier` is
-- how fast the shooter moves.
function Brass.throw(caliber: string, port: CFrame, carrier: Vector3, ignore: { Instance }, mine: boolean?)
	turn = turn % Speed.now().cases + 1
	if shells[turn] == nil or shells[turn].body.Parent == nil then
		shells[turn] = new()
	end
	local shell = shells[turn]
	local body = shell.body
	shell.turn += 1
	body.Anchored = true
	local case = dress(shell, caliber, if mine then OWN else 1)
	body.CFrame = port * MOUTH
	body.Anchored = false
	local way, spin = Cases.throw(case, math.random(), math.random(), math.random())
	body.AssemblyLinearVelocity = carrier
		+ port.RightVector * way.X
		+ port.UpVector * way.Y
		- port.LookVector * way.Z
	body.AssemblyAngularVelocity = Vector3.new(math.random(), math.random() * 1.3, math.random()) * spin
	task.delay(FALL, lands, port.Position + port.RightVector * 3, ignore)
	local mine = shell.turn
	task.delay(STILL, function()
		if shell.turn == mine then
			body.Anchored = true -- no more work for the physics
		end
	end)
end

function Brass.start(parent: Instance)
	folder = parent
end

return Brass
