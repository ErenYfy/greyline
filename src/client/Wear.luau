--!strict
-- Puts the real models on every soldier this client can see. Where each mesh
-- goes is worked out in Shared/Wear/Fit; the models are on
-- the shelf Wear (client/Models), one MeshPart per piece.
local CollectionService = game:GetService("CollectionService")
local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Models = require("./Models")
local Check = require(ReplicatedStorage.Shared.Wear.Check)
local Cloth = require(ReplicatedStorage.Shared.Wear.Cloth)
local Far = require(ReplicatedStorage.Shared.Wear.Far)
local Fit = require(ReplicatedStorage.Shared.Wear.Fit)
local Light = require(ReplicatedStorage.Shared.Wear.Light)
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

local NEXT = "NextGear"
local CLEAR = 0.98
local SOON, LATE = 0.25, 4 -- seconds new gear needs at least, and at most

local SWINGS = { "NightVisionDown", "VisorDown", "Prone", "PackEmptied" }

local HANDS = 9 -- studs somebody who searches a body is away from it at most
local LIFT = 0.5 -- of the way to them what they take is seen to go
local TAKE = TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.In)

local SWING = TweenInfo.new(Vision.SWING, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut)

type Meshes = { [string]: MeshPart }

-- A piece and its light one, and how far one sees through it. Only one of them is seen.
type Both = { mesh: MeshPart, item: string, name: string, twin: MeshPart?, clear: number? }

-- What each character has on now: every piece by item and name, to swing it.
type Dressed = {
	worn: string,
	welds: { [string]: Weld },
	turns: { [string]: CFrame },
	looks: { { mesh: MeshPart, look: SurfaceAppearance, far: Color3 } },
	plain: boolean, -- in plain colours, its pictures not in memory
	meshes: { Both }, -- what has a light model as well
	light: boolean, -- and wears it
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

-- The light model of this item, or nothing while it is on its way.
local lights: { [string]: Meshes } = {} -- by the light model's own name: colours share one
local function lightOf(item: string): Meshes?
	local id = Light[item]
	if lights[id] == nil then
		lights[id] = {}
		Models.with({ `WearLite/{id}` }, function()
			local source = Models.find("WearLite", id)
			if source == nil then
				return -- this copy doesn't have it: they keep the full one
			end
			ContentProvider:PreloadAsync({ source }) -- or the gear would be gone for a moment
			for _, mesh in source:GetDescendants() do
				if mesh:IsA("MeshPart") then
					lights[id][mesh.Name] = mesh
				end
			end
		end)
	end
	return if next(lights[id]) then lights[id] else nil
end

-- The same piece with the light shape, in the same place. Giving the piece itself another
-- shape (ApplyMesh) makes the whole game stand still, for 20 seconds at worst.
local function twin(now: Dressed, mesh: MeshPart, source: MeshPart): MeshPart
	local copy = source:Clone()
	copy:ClearAllChildren()
	copy.Name, copy.Size, copy.CFrame = mesh.Name, mesh.Size, mesh.CFrame
	copy.TextureID, copy.Color, copy.Material = mesh.TextureID, mesh.Color, mesh.Material
	copy.Anchored, copy.Massless, copy.CastShadow = false, true, mesh.CastShadow
	copy.CanCollide, copy.CanTouch, copy.CanQuery = false, false, false
	local own = mesh:FindFirstChildOfClass("SurfaceAppearance")
	for _, one in now.looks do
		if one.mesh == mesh then -- its picture may be off just now, and goes on with the others
			own = nil
			local look = one.look:Clone()
			look.Parent = if now.plain then nil else copy
			table.insert(now.looks, { mesh = copy, look = look, far = one.far })
			break
		end
	end
	if own then
		own:Clone().Parent = copy
	end
	local weld = Instance.new("Weld")
	weld.Part0, weld.Part1, weld.Parent = mesh, copy, copy
	copy.Parent = mesh.Parent
	return copy
end

-- Something that just came isn't drawn for a moment, and somebody would stand there
-- undressed. So what it stands in for stays this many seconds longer.
local STAYS = 0.6

-- Puts the light models on somebody, or the full ones. The pictures stay.
function Wear.light(character: Model, light: boolean)
	local now = dressed[character]
	if now == nil or now.light == light then
		return
	end
	local from: { [string]: Meshes } = {}
	for _, piece in if light then now.meshes else {} do
		local meshes = lightOf(piece.item)
		if meshes then
			from[piece.item] = meshes
		elseif not Models.missing(`WearLite/{Light[piece.item]}`) then
			return -- again in a moment: all of it, or the coat would fit badly to itself
		end -- or this copy has none: that one thing stays full
	end
	now.light = light
	for _, piece in now.meshes do
		local source = (from[piece.item] or {})[piece.name]
		if piece.twin == nil and source then
			piece.clear, piece.twin = piece.mesh.Transparency, twin(now, piece.mesh, source)
		end
		local shown = if light then piece.twin else piece.mesh
		if piece.twin and shown then
			shown.Transparency = piece.clear or 0
		end
	end
	task.delay(STAYS, function()
		if now.light ~= light then
			return -- turned back meanwhile
		end
		for _, piece in now.meshes do
			if piece.twin then
				(if light then piece.mesh else piece.twin).Transparency = 1
			end
		end
	end)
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
		lying = character:GetAttribute("Prone") == true,
	}
end

-- Only a visor, night vision or the pack of someone who lies down or was searched moved: move it
-- instead of dressing again.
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
				for _, one in now.meshes do
					if one.mesh == mesh and one.twin then
						TweenService:Create(one.twin, SWING, { Size = piece.size }):Play()
					end
				end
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
	local kept: { [Instance]: boolean } = {}
	for key in stays do
		kept[now.welds[key].Part1 :: BasePart] = true
	end
	local twins: { [Instance]: MeshPart } = {}
	for _, one in now.meshes do
		if one.twin then
			twins[one.mesh] = one.twin
			kept[one.twin] = kept[one.mesh]
		end
	end
	local looks, meshes = {}, {}
	for _, one in now.looks do
		if kept[one.mesh] then
			table.insert(looks, one)
		end
	end
	for _, one in now.meshes do
		if kept[one.mesh] then
			table.insert(meshes, one)
		end
	end
	now.looks, now.meshes = looks, meshes
	for key, weld in now.welds do
		local piece, mesh, body = stays[key], weld.Part1, weld.Part0
		if piece then
			weld.C0 = piece.offset * now.turns[key]
			if mesh then
				mesh.Size = piece.size
				if twins[mesh] then
					twins[mesh].Size = piece.size
				end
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
			if twins[mesh] then
				task.delay(TAKE.Time, twins[mesh].Destroy, twins[mesh])
			end
		elseif mesh then
			mesh:Destroy()
			if twins[mesh] then
				twins[mesh]:Destroy()
			end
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

-- New gear is white until its pictures are there. So it hangs on the body all but
-- invisible at first, which makes them load, and the old gear stays until then.
local function follow(character: Model, now: Dressed, gear: Model)
	local clear: { [MeshPart]: number } = {}
	for _, mesh in gear:GetChildren() do
		if mesh:IsA("MeshPart") then
			clear[mesh] = mesh.Transparency
			mesh.Transparency = math.max(mesh.Transparency, CLEAR)
		end
	end
	gear.Name = NEXT
	gear.Parent = character
	local done = false
	local function change()
		if done or gear.Parent ~= character then
			return -- something newer came
		end
		done = true
		for mesh, before in clear do
			mesh.Transparency = before
		end
		local old = character:FindFirstChild("Gear")
		if old then
			old:Destroy()
		end
		gear.Name = "Gear"
		local was = dressed[character]
		if was and was.plain ~= now.plain then
			paint(now, was.plain)
		end
		dressed[character] = now
		swing(character, now)
	end
	task.delay(LATE, change)
	task.spawn(function()
		ContentProvider:PreloadAsync(gear:GetChildren())
		task.wait(SOON)
		change()
	end)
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
	local now: Dressed =
		{ worn = text, welds = {}, turns = {}, looks = {}, plain = false, meshes = {}, light = false }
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
		if Light[piece.item] then
			table.insert(now.meshes, { mesh = mesh, item = piece.item, name = piece.name })
		end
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
		if look == nil and mesh.TextureID ~= "" and Cloth.is(piece.item, piece.name) then
			mesh.Material = Enum.Material.Fabric
		end
		local far = Far[piece.item] and Far[piece.item][piece.name]
		local isHead = part ~= nil and string.sub(piece.item, 1, 5) == "head_"
		if part and piece.item ~= HEAD then
			local colour = Color3.fromRGB(part.colour[1], part.colour[2], part.colour[3])
			mesh.Color = colour -- a face is clear where the skin is
			if isHead and look and look.AlphaMode == Enum.AlphaMode.Opaque then
				mesh.Color = body.Color -- seen only until its picture is there
			end
			if look and not isHead then
				look.Color = colour -- hair is grey
			end
			-- Hair that is painted on would be a solid cap without its picture.
			if look and look.AlphaMode ~= Enum.AlphaMode.Transparency then
				-- A face without its picture is skin.
				table.insert(
					now.looks,
					{ mesh = mesh, look = look, far = if isHead then body.Color else colour }
				)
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
	local old = character:FindFirstChild("Gear")
	local next = character:FindFirstChild(NEXT)
	if next then
		next:Destroy()
	end
	if old and before and not now.plain then
		follow(character, now, gear)
	else
		dressed[character] = now
		gear.Parent = character
		if old then
			old:Destroy()
		end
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
