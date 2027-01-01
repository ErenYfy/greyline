--!strict
-- Leaves out of the town what nobody can see, because small things cost as much
-- as big ones: the cloth inside furniture that is still shut, furniture behind
-- the end of the mist, and slight things that are only a few pixels big. How
-- small is a matter of the level (shared/Speed), and so is what throws a shadow.
--
-- It only hides them on this screen. What stops people, sight and bullets are the
-- plain blocks around them, and nothing somebody could be behind ever goes.
local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Furniture = require(ReplicatedStorage.Shared.Map.Containers)
local Rules = require(ReplicatedStorage.Shared.Speed)
local Speed = require("./Speed")

local Clutter = {}

local EVERY = 0.3 -- seconds
local BEYOND, SLACK = 25, 20 -- studs behind the end of the mist, and until it goes
local INSIDE = { "Folds", "Packing" } -- how the names of parts end that only show when it is open

type Piece = { part: BasePart, size: number }
type Box = {
	model: Model,
	kind: Furniture.Kind,
	pieces: { Piece },
	slight: { [BasePart]: boolean },
	inside: { [BasePart]: boolean },
	open: boolean, -- a leaf has begun to move; it never shuts again
	away: boolean,
}

local boxes: { [Instance]: Box } = {}
local slight: { [BasePart]: number } = {} -- its longest side
local casting: { [BasePart]: number } = {} -- what throws a shadow by itself, and its longest side

local function long(part: BasePart): number
	return math.max(part.Size.X, part.Size.Y, part.Size.Z)
end

local function hide(part: BasePart, hidden: boolean)
	local to = if hidden then 1 else 0
	if part.LocalTransparencyModifier ~= to then
		part.LocalTransparencyModifier = to
	end
end

local function cast(part: BasePart, least: number)
	local size = casting[part]
	if size and part.CastShadow ~= (size >= least) then
		part.CastShadow = size >= least
	end
end

local function know(part: BasePart)
	if part.CastShadow and casting[part] == nil then
		casting[part] = long(part)
		cast(part, Speed.now().casts)
	end
end

local function isInside(name: string): boolean
	for _, ending in INSIDE do
		if string.sub(name, -#ending) == ending then
			return true
		end
	end
	return false
end

local function look(box: Box, eye: Vector3, view: number, least: number)
	local away = (box.model:GetPivot().Position - eye).Magnitude
	box.away = away > Lighting.FogEnd + BEYOND + (if box.away then 0 else SLACK)
	for _, piece in box.pieces do
		local part = piece.part
		hide(
			part,
			box.away
				or (box.inside[part] and not box.open)
				or (box.slight[part] and not Rules.seen(piece.size, away, view, least))
		)
	end
end

local function addBox(model: Instance)
	local kind = Furniture.get(model:GetAttribute("Kind"))
	if kind == nil or not model:IsA("Model") or boxes[model] then
		return
	end
	local box: Box =
		{ model = model, kind = kind, pieces = {}, slight = {}, inside = {}, open = false, away = false }
	boxes[model] = box
	local function add(part: Instance)
		if part:IsA("BasePart") and part.Transparency < 1 then
			table.insert(box.pieces, { part = part, size = long(part) })
			box.slight[part] = Rules.slight(part.Size)
			box.inside[part] = isInside(part.Name)
			know(part)
		end
	end
	for _, part in model:GetChildren() do
		add(part)
	end
	model.ChildAdded:Connect(add) -- a big one comes in pieces
	local function changed()
		local camera = workspace.CurrentCamera
		if camera and not box.open then
			box.open = true
			look(box, camera.CFrame.Position, camera.FieldOfView, Speed.now().small)
		end
	end
	for name in kind.leaves do
		if model:GetAttribute(name) ~= nil then
			box.open = true
		end
		-- At once: the lid is already on its way.
		model:GetAttributeChangedSignal(name):Connect(changed)
	end
end

local function addThing(part: Instance)
	if part:IsA("BasePart") and part:GetAttribute("Leaf") == nil then
		if slight[part] == nil and part.Transparency < 1 and Rules.slight(part.Size) then
			slight[part] = long(part)
		end
		know(part)
	end
end

local function step()
	local camera = workspace.CurrentCamera
	if camera == nil then
		return
	end
	local eye, view, level = camera.CFrame.Position, camera.FieldOfView, Speed.now()
	for _, box in boxes do
		look(box, eye, view, level.small)
	end
	for part, size in slight do
		hide(part, not Rules.seen(size, (part.Position - eye).Magnitude, view, level.small))
	end
end

function Clutter.start()
	CollectionService:GetInstanceAddedSignal(Furniture.TAG):Connect(addBox)
	CollectionService:GetInstanceRemovedSignal(Furniture.TAG):Connect(function(model)
		local box = boxes[model]
		for _, piece in if box then box.pieces else {} do
			casting[piece.part] = nil
		end
		boxes[model] = nil
	end)
	for _, model in CollectionService:GetTagged(Furniture.TAG) do
		addBox(model)
	end
	task.spawn(function()
		local street = workspace:WaitForChild("Street", math.huge) :: Instance
		-- Things go and come back as the mist hides them (they stay the same ones).
		street.ChildAdded:Connect(addThing)
		for _, part in street:GetChildren() do
			addThing(part)
		end
	end)
	local waited, casts = EVERY, Speed.now().casts
	RunService.Heartbeat:Connect(function(dt)
		waited += dt
		if waited < EVERY then
			return
		end
		waited = 0
		step()
		local least = Speed.now().casts
		if least ~= casts then
			casts = least
			for part in casting do
				cast(part, least)
			end
		end
	end)
end

return Clutter
