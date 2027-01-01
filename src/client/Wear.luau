--!strict
-- Puts the real models on every soldier this client can see. Where each mesh
-- goes is worked out in Shared/Wear/Fit; the models are on
-- the shelf Wear (client/Models), one MeshPart per piece.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Models = require("./Models")
local Check = require(ReplicatedStorage.Shared.Wear.Check)
local Far = require(ReplicatedStorage.Shared.Wear.Far)
local Fit = require(ReplicatedStorage.Shared.Wear.Fit)
local Looks = require(ReplicatedStorage.Shared.Wear.Looks)
local Shapes = require(ReplicatedStorage.Shared.Wear.Shapes)
local Types = require(ReplicatedStorage.Shared.Wear.Types)
local Vision = require(ReplicatedStorage.Shared.Wear.Vision)
local Worn = require(ReplicatedStorage.Shared.Wear.Worn)

local Wear = {}

-- The head of everybody who isn't a player. It lies over the plain one, which has
-- only a smile. Players have the one they made (Wear/Looks), and some enemies have
-- another one, in their attribute Head.
local HEAD = "head_soldier"

local function headOf(character: Model): string
	local own = character:GetAttribute("Head")
	return if type(own) == "string" and not Models.missing(`Wear/{own}`) then own else HEAD
end

local SWINGS = { "NightVisionDown", "VisorDown", "PackEmptied" }

local HANDS = 9 -- studs somebody who searches a body is away from it at most
local LIFT = 0.5 -- of the way to them what they take is seen to go
local TAKE = TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.In)

local SWING = TweenInfo.new(Vision.SWING, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut)

type Meshes = { [string]: MeshPart }

-- What each character has on now: every piece by item and name, to swing it.
type Dressed = {
	worn: string,
	welds: { [string]: Weld },
	turns: { [string]: CFrame },
	looks: { { mesh: MeshPart, look: SurfaceAppearance, far: Color3 } },
	plain: boolean, -- in plain colours, its pictures not in memory
}
local dressed: { [Model]: Dressed } = {}
-- By character: dress it again soon. Someone who walks out of sight and back
-- comes up as new each time, with everything connected before still in place.
local watched: { [Model]: () -> () } = {}
local mates: { [string]: boolean } = {} -- the user ids of your squad in the lobby
local models: { [string]: Meshes } = {}

local function textured(mesh: MeshPart): boolean
	return mesh.TextureID ~= "" or mesh:FindFirstChildOfClass("SurfaceAppearance") ~= nil
end

local function load(id: string): Meshes
	if models[id] then
		return models[id]
	end
	local source = Models.find("Wear", id)
	local meshes: Meshes = {}
	if source then
		local found: { [string]: Check.Found } = {}
		for _, mesh in source:GetDescendants() do
			if mesh:IsA("MeshPart") then
				meshes[mesh.Name] = mesh
				found[mesh.Name] = { size = mesh.Size, textured = textured(mesh) }
			end
		end
		if RunService:IsStudio() then
			for _, problem in Check.problems(id, found) do
				warn(`[Wear] {id}: {problem}`)
			end
		end
	end
	models[id] = meshes
	return meshes
end

-- Whether someone comes into view so far away that pictures would be wasted on
-- them. Client/Nearby knows; in the hideout everybody is close.
Wear.isFar = nil :: ((character: Model) -> boolean)?

local function paint(now: Dressed, plain: boolean)
	now.plain = plain
	for _, piece in now.looks do
		if plain then
			piece.mesh.Color = piece.far
			piece.mesh.Material = Enum.Material.Fabric
			piece.look.Parent = nil
		else
			piece.look.Parent = piece.mesh
		end
	end
end

-- Takes the pictures off somebody's gear, or puts them back.
function Wear.plain(character: Model, plain: boolean)
	local now = dressed[character]
	if now and now.plain ~= plain then
		paint(now, plain)
	end
end

local function pose(character: Model): Fit.Pose
	return {
		packEmptied = character:GetAttribute("PackEmptied") :: number?,
		nightVisionDown = character:GetAttribute("NightVisionDown") == true,
		visorDown = character:GetAttribute("VisorDown") == true,
	}
end

-- Only a visor or night vision moved, or a pack was emptied: move it instead of dressing again.
local function swing(character: Model, now: Dressed)
	for _, piece in Fit.solve(Worn.read(now.worn), pose(character)) do
		local key = `{piece.item}/{piece.name}`
		local weld = now.welds[key]
		if weld then
			local goal = piece.offset * now.turns[key]
			if not weld.C0:FuzzyEq(goal, 1e-3) then
				TweenService:Create(weld, SWING, { C0 = goal }):Play()
			end
			local mesh = weld.Part1
			if mesh and not mesh.Size:FuzzyEq(piece.size, 1e-3) then
				TweenService:Create(mesh, SWING, { Size = piece.size }):Play()
			end
		end
	end
end

-- Who takes things off this body: the one next to it. Nil for somebody alive.
local function taker(character: Model): BasePart?
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local middle = character:FindFirstChild("HumanoidRootPart")
	if humanoid == nil or humanoid.Health > 0 or middle == nil or not middle:IsA("BasePart") then
		return nil
	end
	local best, near: BasePart? = HANDS, nil
	for _, player in Players:GetPlayers() do
		local other = player.Character
		local root = other and other ~= character and other:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then
			local away = (root.Position - middle.Position).Magnitude
			if away < best then
				best, near = away, root
			end
		end
	end
	return near
end

-- When things only came off, just those go, at once: nothing has to load for it, and the rest
-- closes up over the gap. Off a dead one they go towards whoever takes them.
-- False when something has to be put on as well: hair from under a helmet, or other gear. Then
-- that is done the long way, and only for hair do the things go first.
local function strip(
	character: Model,
	text: string,
	ids: { string },
	mine: { [string]: Looks.Piece }
): boolean
	local now = dressed[character]
	if now == nil or now.worn == text or character:FindFirstChild("Gear") == nil then
		return false
	end
	local stays: { [string]: Types.Placed } = {}
	local all = true
	for _, piece in Fit.solve(ids, pose(character)) do
		local key = `{piece.item}/{piece.name}`
		local part = mine[piece.item]
		if now.welds[key] then
			stays[key] = piece
		elseif part == nil then
			return false
		elseif part.only == nil or part.only == piece.name then
			all = false
		end
	end
	local next = character:FindFirstChild("NextGear") -- was still loading, and is out of date
	if next then
		next:Destroy()
	end
	local hands = taker(character)
	local looks = {}
	for _, one in now.looks do
		for key in stays do
			if now.welds[key].Part1 == one.mesh then
				table.insert(looks, one)
				break
			end
		end
	end
	now.looks = looks
	for key, weld in now.welds do
		local piece, mesh, body = stays[key], weld.Part1, weld.Part0
		if piece then
			weld.C0 = piece.offset * now.turns[key]
			if mesh then
				mesh.Size = piece.size
			end
			continue
		end
		now.welds[key], now.turns[key] = nil, nil
		local hair = string.match(key, "^hair_") or string.match(key, "^beard_")
		if mesh and body and hands and not hair then
			local way = (hands.Position - mesh.Position) * LIFT
			local goal = body.CFrame:ToObjectSpace(mesh.CFrame + way)
			TweenService:Create(weld, TAKE, { C0 = goal }):Play()
			task.delay(TAKE.Time, mesh.Destroy, mesh)
		elseif mesh then
			mesh:Destroy()
		end
	end
	now.worn = text
	return all
end

-- The head, hair and beard of this one, by model.
local function own(character: Model, ids: { string }): { [string]: Looks.Piece }
	local look = Looks.read(character:GetAttribute("Soldier"))
	if look == nil or Models.missing(`Wear/head_{look.face}`) then
		local head = headOf(character)
		return { [head] = { id = head, colour = { 255, 255, 255 } } }
	end
	local covered, masked = false, false
	for _, id in ids do
		local shape = Shapes.get(id)
		covered = covered or shape ~= nil and (shape.kind == "helmet" or shape.kind == "hat")
		masked = masked or shape ~= nil and shape.kind == "face" or id == "hp_mandible"
	end
	local pieces = {}
	for _, piece in Looks.pieces(look, covered, masked) do
		pieces[piece.id] = piece
	end
	return pieces
end

local function dress(character: Model)
	-- In the lobby everybody has a soldier, but only your own, your squad's and the
	-- traders are ever shown.
	local folder = character.Parent
	if
		folder
		and folder.Name == "Mannequins"
		and character.Name ~= tostring(Players.LocalPlayer.UserId)
		and character:GetAttribute("Trader") == nil
		and not mates[character.Name]
	then
		return
	end
	local text = character:GetAttribute("Worn")
	if type(text) ~= "string" then
		return
	end
	local ids = Worn.read(text)
	local mine = own(character, ids)
	for id in mine do
		table.insert(ids, id)
	end
	local names = {}
	for _, id in ids do
		table.insert(names, `Wear/{id}`)
	end
	if not Models.here(names) then
		Models.with(names, function()
			local again = watched[character]
			if again then
				again()
			end
		end)
		return
	end
	if strip(character, text, ids, mine) then
		return
	end
	local gear = Instance.new("Model")
	gear.Name = "Gear"
	local placed = Fit.solve(ids, pose(character))
	local now: Dressed = { worn = text, welds = {}, turns = {}, looks = {}, plain = false }
	for _, piece in placed do
		local body = character:FindFirstChild(piece.body)
		local source = load(piece.item)[piece.name]
		local part = mine[piece.item]
		if
			source == nil
			or body == nil
			or not body:IsA("BasePart")
			or (part and part.only and part.only ~= piece.name)
		then
			continue
		end
		local mesh = source:Clone()
		mesh.Size = piece.size
		mesh.Anchored = false
		mesh.Massless = true
		mesh.CanCollide = false
		mesh.CanTouch = false
		mesh.CanQuery = false -- bullets hit the body underneath
		local lens = (Shapes.get(piece.item) :: any).lens
		if lens and lens.name == piece.name then
			mesh.Transparency = 1 - lens.alpha
			mesh.CastShadow = false
		end
		local look = mesh:FindFirstChildOfClass("SurfaceAppearance")
		local far = Far[piece.item] and Far[piece.item][piece.name]
		local isHead = part ~= nil and string.sub(piece.item, 1, 5) == "head_"
		if part and piece.item ~= HEAD then
			local colour = Color3.fromRGB(part.colour[1], part.colour[2], part.colour[3])
			mesh.Color = colour -- a face is clear where the skin is
			if look and not isHead then
				look.Color = colour -- hair is grey
			end
			-- Hair that is painted on would be a solid cap without its picture.
			if look and look.AlphaMode ~= Enum.AlphaMode.Transparency then
				table.insert(now.looks, { mesh = mesh, look = look, far = colour })
			end
		elseif look and far and mesh.Transparency == 0 then
			table.insert(now.looks, { mesh = mesh, look = look, far = Color3.fromHex(far) })
		end
		-- The model is laid out facing -Z; the mesh inside may be turned.
		local offset = piece.offset * source.CFrame.Rotation
		mesh.CFrame = body.CFrame * offset
		local weld = Instance.new("Weld")
		weld.Part0, weld.Part1, weld.C0 = body, mesh, offset
		weld.Parent = mesh
		local key = `{piece.item}/{piece.name}`
		now.welds[key], now.turns[key] = weld, source.CFrame.Rotation
		mesh.Parent = gear
		if isHead then
			-- Only for this player's eyes: bullets still hit it, and on the server
			-- it is as solid as before.
			body.Transparency = 1
			for _, thing in body:GetChildren() do
				if thing:IsA("Decal") then
					thing.Transparency = 1
				end
			end
		end
	end
	for _, id in ids do
		-- Cloth moves a little apart at the joints: show its colour, not the body's.
		for name, hex in (Shapes.get(id) and (Shapes.get(id) :: any).tint) or {} do
			local body = character:FindFirstChild(name)
			if body and body:IsA("BasePart") then
				body.Color = Color3.fromHex(hex)
			end
		end
	end
	local before = dressed[character]
	if before then
		paint(now, before.plain)
	elseif Wear.isFar and Wear.isFar(character) then
		paint(now, true)
	end
	dressed[character] = now
	local old = character:FindFirstChild("Gear")
	gear.Parent = character
	if old then
		old:Destroy()
	end
end

local function checkBody(character: Model)
	local sizes: { [string]: Vector3 } = {}
	for _, part in character:GetChildren() do
		if part:IsA("BasePart") then
			sizes[part.Name] = part.Size
		end
	end
	for _, problem in Check.body(sizes) do
		warn(`[Wear] {character.Name}'s body: {problem}`)
	end
end

local function watch(character: Instance)
	if not character:IsA("Model") then
		return
	end
	local again = watched[character]
	if again then
		again()
		return
	end
	-- Several things often change at once, and body parts arrive one by one.
	local waiting = false
	local function soon()
		if waiting then
			return
		end
		waiting = true
		task.defer(function()
			waiting = false
			if character.Parent then
				dress(character)
			end
		end)
	end
	watched[character] = soon
	character:GetAttributeChangedSignal("Worn"):Connect(soon)
	character:GetAttributeChangedSignal("Soldier"):Connect(soon)
	for _, name in SWINGS do
		character:GetAttributeChangedSignal(name):Connect(function()
			local now = dressed[character]
			if now and now.worn == character:GetAttribute("Worn") then
				swing(character, now)
			else
				soon()
			end
		end)
	end
	character.Destroying:Once(function()
		dressed[character], watched[character] = nil, nil
	end)
	character.ChildAdded:Connect(function(child)
		if child:IsA("BasePart") then
			soon()
		end
	end)
	soon()
	if RunService:IsStudio() then
		task.delay(2, checkBody, character) -- its parts can arrive later
	end
end

-- Whose soldiers stand beside yours in the lobby. The others aren't dressed.
function Wear.beside(ids: { [string]: boolean })
	local before = mates
	mates = ids
	for character, soon in watched do
		if ids[character.Name] and not before[character.Name] then
			soon()
		end
	end
end

function Wear.start()
	CollectionService:GetInstanceAddedSignal("Soldier"):Connect(watch)
	for _, character in CollectionService:GetTagged("Soldier") do
		watch(character)
	end
end

return Wear
