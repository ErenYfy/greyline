--!strict
-- Draws the trees. The server only has their trunks, which stop people, sight
-- and bullets. Here a whole tree stands on the ones nearby, and a light one with
-- a few big branches on all others.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Speed = require("./Speed")

local Trees = {}

local TAG = "Tree"
local FAR = "_far"
local SLACK = 12 -- studs further out before a whole tree becomes a light one again
local BUDGET = 0.0015 -- seconds a frame may spend on it

type Tree = { trunk: BasePart, id: string, model: Model?, whole: boolean }

local trees: { Tree } = {}
local places: { [Instance]: number } = {}
local spare: { [string]: { Model } } = {}
local folder = Instance.new("Folder")
folder.Name = "Trees"

local function take(props: Instance, id: string): Model?
	local old = spare[id] and table.remove(spare[id])
	if old then
		return old
	end
	local source = props:FindFirstChild(id)
	if source == nil then
		return nil
	end
	local model = source:Clone() :: Model
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = true
			part.CanCollide, part.CanQuery, part.CanTouch = false, false, false
			part.CastShadow = string.sub(id, -#FAR) ~= FAR
		end
	end
	return model
end

local function give(tree: Tree)
	local model = tree.model
	if model then
		local id = if tree.whole then tree.id else tree.id .. FAR
		model.Parent = nil
		spare[id] = spare[id] or {}
		table.insert(spare[id], model)
		tree.model = nil
	end
end

local function draw(props: Instance, tree: Tree, eye: Vector3)
	local away = ((tree.trunk.Position - eye) * Vector3.new(1, 0, 1)).Magnitude
	local whole = away < Speed.now().trees + (if tree.whole then SLACK else 0)
	if tree.model and tree.whole == whole then
		return
	end
	give(tree)
	tree.whole = whole
	local model = take(props, if whole then tree.id else tree.id .. FAR)
	if model then
		local size = (tree.trunk:GetAttribute("Size") or 1) :: number
		if math.abs(model:GetScale() - size) > 1e-3 then
			model:ScaleTo(size)
		end
		model:PivotTo(tree.trunk.CFrame * CFrame.new(0, -tree.trunk.Size.Y / 2, 0))
		model.Parent = folder
		tree.model = model
	end
end

function Trees.start()
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local props = assets and assets:FindFirstChild("Props")
	if props == nil then
		return -- the server has already named what is missing
	end
	folder.Parent = workspace
	-- Trunks come and go with what the server streams.
	local function add(trunk: Instance)
		local id = trunk:GetAttribute("Prop")
		if trunk:IsA("BasePart") and type(id) == "string" and places[trunk] == nil then
			table.insert(trees, { trunk = trunk, id = id, model = nil, whole = false })
			places[trunk] = #trees
		end
	end
	CollectionService:GetInstanceAddedSignal(TAG):Connect(add)
	CollectionService:GetInstanceRemovedSignal(TAG):Connect(function(trunk)
		local i = places[trunk]
		if i then
			give(trees[i])
			local last = table.remove(trees) :: Tree
			if last.trunk ~= trunk then
				trees[i] = last
				places[last.trunk] = i
			end
			places[trunk] = nil
		end
	end)
	for _, trunk in CollectionService:GetTagged(TAG) do
		add(trunk)
	end
	-- A few at a time, round and round.
	local next = 1
	RunService.Heartbeat:Connect(function()
		local camera = workspace.CurrentCamera
		if camera == nil then
			return
		end
		local eye, stop = camera.CFrame.Position, os.clock() + BUDGET
		for _ = 1, #trees do
			next = if next >= #trees then 1 else next + 1
			draw(props, trees[next], eye)
			if os.clock() > stop then
				break
			end
		end
	end)
end

return Trees
