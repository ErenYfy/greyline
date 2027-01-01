--!strict
-- Moves the doors and drawers of furniture that is searched, shows the things
-- that stand in it, and lets the hand pull it open. Everyone near sees and hears
-- the same; the server says what is open (server/Containers).
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local FreeHand = require("./FreeHand")
local Items = require(ReplicatedStorage.Shared.Items)
local Layout = require(ReplicatedStorage.Shared.Map.Containers)
local Lying = require("./Lying")
local Net = require(ReplicatedStorage.Shared.Net)
local ReachPose = require(ReplicatedStorage.Shared.View.ReachPose)
local Roots = require(ReplicatedStorage.Shared.Inventory.Roots)
local Senses = require(ReplicatedStorage.Shared.Ai.Senses)
local Sfx = require("./Sfx")
local Sounds = require(ReplicatedStorage.Shared.Sounds)

local Containers = {}

local FAR = Senses.carries(Senses.LOUDNESS.drawer) -- studs one hears it
local LOUD = 0.55
local PUSHED = 0.3 -- a drawer that goes back in
local LATE = 0.5 -- seconds after which an opening isn't news any more
local TURNED = 32 -- degrees a thing may stand turned away from the front
local SHADE = 0.9 -- how much of the room's daylight gets to what stands inside
-- Eyes that look into a dark cupboard get used to it: a weak light before what
-- one searches, only for oneself.
local GLOW = 1
local GLOW_RANGE = 5
local GLOW_TIME = 0.8 -- seconds until they are
local HOLDS = 0.45 -- seconds the hand goes along with a lid, then it's out of the way
local EXTRA = "@extra"
local GLOW_AT = Vector3.new(0, 0.25, 0.4) -- metres from where one looks

type Shown = { id: string, grid: number, x: number, y: number, w: number, h: number }
type Thing = {
	model: Model?,
	size: Vector3, -- studs, as big as it really is
	shown: Shown,
	leaf: string,
	at: CFrame, -- studs, see Layout.fit
}

type Box = {
	model: Model,
	kind: Layout.Kind,
	scale: number,
	light: number,
	rest: { [string]: { { part: BasePart, at: CFrame } } }, -- by leaf, from the model's pivot
	since: { [string]: number }, -- server time a leaf opens
	back: { [string]: number }, -- and is pushed back
	heard: { [string]: boolean }, -- by the name of the attribute
	resting: boolean, -- nothing in it moves
	things: { [string]: Thing },
	list: { Shown }, -- what the server said stands in it
	extra: string?, -- a thing only this player sees, see Containers.extra
}

local boxes: { [Instance]: Box } = {}
local links: { [BasePart]: Model } = {}
local early: { [Instance]: { Shown } } = {} -- news about one that isn't here yet
local glow: { light: PointLight, spot: Attachment, share: number, most: number, on: boolean }? = nil

local function studs(box: Box, at: CFrame): CFrame
	return CFrame.new(at.Position * box.scale) * at.Rotation
end

local function openness(box: Box, leaf: Layout.Leaf): number
	local now = workspace:GetServerTimeNow()
	local since, back = box.since[leaf.name], box.back[leaf.name]
	return Layout.openness(leaf, since and now - since, back and now - back)
end

-- Where a leaf's things are moved to right now, in the world.
local function frame(box: Box, leaf: Layout.Leaf): CFrame
	return box.model:GetPivot() * studs(box, Layout.moved(leaf, openness(box, leaf)))
end

-- What stands on a shelf stays when the door opens; what lies in a drawer or in
-- half a suitcase comes along.
local function thingAt(box: Box, thing: Thing): CFrame
	local leaf = box.kind.leaves[thing.leaf]
	if leaf.carries then
		return frame(box, leaf) * studs(box, Layout.moved(leaf, 1)):Inverse() * thing.at
	end
	return (if leaf.slide then frame(box, leaf) else box.model:GetPivot()) * thing.at
end

local function pose(box: Box)
	for name, leaf in box.kind.leaves do
		local at = frame(box, leaf)
		for _, piece in box.rest[name] do
			piece.part.CFrame = at * piece.at
		end
	end
	for _, thing in box.things do
		if thing.model then
			thing.model:PivotTo(thingAt(box, thing))
		end
	end
end

-- Once, when it begins to move.
local function hear(box: Box, leaf: Layout.Leaf, name: string, passed: number, loud: number)
	if passed >= 0 and not box.heard[name] then
		box.heard[name] = true
		if passed < LATE then
			Sfx.at(Sounds.takes(leaf.sound), box.model:GetPivot() * (leaf.handle * box.scale), loud, FAR)
		end
	end
end

local function stepGlow(dt: number)
	local now = glow
	if now == nil then
		return
	end
	now.share = math.clamp(now.share + (if now.on then dt else -dt) / GLOW_TIME, 0, 1)
	now.light.Brightness = now.share * now.most
	if not now.on and now.share == 0 then
		now.spot:Destroy()
		glow = nil
	end
end

local function step(dt: number)
	stepGlow(dt)
	local now = workspace:GetServerTimeNow()
	for _, box in boxes do
		if box.resting then
			continue
		end
		local moving = false
		for name, since in box.since do
			local leaf = box.kind.leaves[name]
			hear(box, leaf, name, now - since, LOUD)
			moving = moving or now - since < leaf.time * Layout.over(leaf)
			local back = box.back[name]
			if back then
				hear(box, leaf, name .. Layout.BACK, now - back, PUSHED)
				moving = moving or now - back < leaf.time
			end
		end
		pose(box)
		box.resting = not moving
	end
end

-- It is darker in there than in the room, and nothing else would tell the light so.
local function darken(model: Model, shade: number)
	for _, thing in model:GetDescendants() do
		if thing:IsA("BasePart") or thing:IsA("SurfaceAppearance") then
			local tinted = thing :: BasePart
			local c = tinted.Color
			tinted.Color = Color3.new(c.R * shade, c.G * shade, c.B * shade)
		end
	end
end

-- Makes room for everything that lies there by now.
local function arrange(box: Box)
	for _, thing in box.things do
		local model, shown = thing.model, thing.shown
		if model == nil then
			continue
		end
		local others: { Layout.Cells } = {}
		for _, other in box.things do
			if other ~= thing and other.shown.grid == shown.grid then
				table.insert(others, other.shown)
			end
		end
		local turn = math.rad(math.sin(shown.x * 7.3 + shown.y * 3.1 + shown.grid * 5.7) * TURNED)
		local cols = Roots[box.kind.root].grids[shown.grid].w
		local at, smaller =
			Layout.fit(box.kind, shown.grid, cols, shown, others, thing.size / box.scale, turn)
		thing.at = studs(box, at)
		model:ScaleTo(smaller)
		model:PivotTo(thingAt(box, thing))
	end
end

-- Where the extra thing goes: behind what the hand opens first, beside the rest.
local function extraAt(box: Box, id: string): Shown?
	local def = Items.get(id)
	if def == nil then
		return nil
	end
	local g = 1
	for i, space in box.kind.spaces do
		if space.leaf == box.kind.first[1].leaf then
			g = i
			break
		end
	end
	local grid = Roots[box.kind.root].grids[g]
	local free = { id = id, grid = g, x = 1, y = 1, w = def.size.w, h = def.size.h }
	for y = 1, grid.h - def.size.h + 1 do
		for x = 1, grid.w - def.size.w + 1 do
			local clear = true
			for _, other in box.list do
				clear = clear
					and (
						other.grid ~= g
						or x >= other.x + other.w
						or other.x >= x + def.size.w
						or y >= other.y + other.h
						or other.y >= y + def.size.h
					)
			end
			if clear then
				free.x, free.y = x, y
				return free
			end
		end
	end
	return free
end

local function show(box: Box, list: { Shown })
	box.list = list
	local wanted: { [string]: Shown } = {}
	local extra = box.extra and extraAt(box, box.extra)
	if extra then
		wanted[`{EXTRA} {extra.id} {extra.x} {extra.y}`] = extra
	end
	for _, thing in list do
		wanted[`{thing.id} {thing.grid} {thing.x} {thing.y} {thing.w}`] = thing
	end
	for key, thing in table.clone(box.things) do
		if wanted[key] == nil then
			if thing.model then
				thing.model:Destroy()
			end
			box.things[key] = nil
		end
	end
	for key, shown in wanted do
		if box.things[key] then
			continue
		end
		local thing: Thing = {
			model = nil,
			size = Vector3.one,
			shown = shown,
			leaf = box.kind.spaces[shown.grid].leaf,
			at = CFrame.identity,
		}
		box.things[key] = thing
		Lying.model(shown.id, nil, function(model, size)
			if box.things[key] ~= thing or boxes[box.model] ~= box then
				model:Destroy()
				return
			end
			darken(model, SHADE + (1 - SHADE) * box.light * 0.5)
			thing.model, thing.size = model, size
			arrange(box)
			model.Parent = box.model
		end)
	end
end

local function add(model: Instance)
	local kind = Layout.get(model:GetAttribute("Kind"))
	if kind == nil or not model:IsA("Model") or boxes[model] then
		return
	end
	local scale, light = model:GetAttribute("Scale"), model:GetAttribute("Light")
	local box: Box = {
		model = model,
		kind = kind,
		scale = if type(scale) == "number" then scale else 1,
		light = if type(light) == "number" then light else 1,
		rest = {},
		since = {},
		back = {},
		heard = {},
		resting = false,
		things = {},
		list = {},
		extra = nil,
	}
	boxes[model] = box
	local pivot = model:GetPivot()
	for name, leaf in kind.leaves do
		local pieces = {}
		for _, part in model:GetChildren() do
			if part:IsA("BasePart") and (part.Name == name or table.find(leaf.with, part.Name)) then
				table.insert(pieces, { part = part, at = pivot:ToObjectSpace(part.CFrame) })
			end
		end
		box.rest[name] = pieces
		local function changed()
			local since = model:GetAttribute(name)
			box.since[name] = if type(since) == "number" then since else nil :: any
			local back = model:GetAttribute(name .. Layout.BACK)
			box.back[name] = if type(back) == "number" then back else nil :: any
			if since == nil then
				box.heard[name], box.heard[name .. Layout.BACK] = nil :: any, nil :: any
			end
			box.resting = false
		end
		model:GetAttributeChangedSignal(name):Connect(changed)
		model:GetAttributeChangedSignal(name .. Layout.BACK):Connect(changed)
		changed()
	end
	if early[model] then
		show(box, early[model])
		early[model] = nil
	end
end

-- Says that this thing to search is the inside of a piece of furniture.
function Containers.link(part: BasePart, model: Model)
	links[part] = model
	part.Destroying:Once(function()
		links[part] = nil
	end)
end

local function boxOf(part: BasePart): Box?
	local model = links[part]
	return if model then boxes[model] else nil
end

-- Somebody here looks into this one now, or into none any more.
function Containers.look(part: BasePart?)
	local box = part and boxOf(part)
	if glow then
		glow.on = false
	end
	if box == nil then
		return
	end
	if glow then
		glow.spot:Destroy()
	end
	local spot = Instance.new("Attachment")
	spot.Parent = workspace.Terrain
	spot.WorldPosition = box.model:GetPivot() * ((box.kind.middle + GLOW_AT) * box.scale)
	local light = Instance.new("PointLight")
	light.Range, light.Shadows, light.Brightness = GLOW_RANGE, false, 0
	light.Parent = spot
	glow = { light = light, spot = spot, share = 0, most = GLOW * (1 - 0.7 * box.light), on = true }
end

local function isShut(box: Box): boolean
	for _, first in box.kind.first do
		if box.since[first.leaf] then
			return false
		end
	end
	return true
end

-- One more thing lies in this one, for nobody else to see. Nil takes it out.
function Containers.extra(model: Model, id: string?)
	local box = boxes[model]
	if box and box.extra ~= id then
		box.extra = id
		show(box, box.list)
	end
end

-- Whether somebody opened this piece of furniture.
function Containers.isOpen(model: Model): boolean
	local box = boxes[model]
	return box ~= nil and not isShut(box)
end

-- Whether this is the inside of a piece of furniture.
function Containers.is(part: BasePart): boolean
	return boxOf(part) ~= nil
end

-- How one looks into it. Nil when it's no furniture.
function Containers.into(part: BasePart): ReachPose.Into?
	local box = boxOf(part)
	if box == nil then
		return nil
	end
	return if box.kind.front then "front" else "above"
end

-- What the key does with it while it's shut. Nil when it's open, or no furniture.
function Containers.shut(part: BasePart): string?
	local box = boxOf(part)
	return if box and isShut(box) then box.kind.open else nil
end

-- The left hand pulls it open. Returns the seconds until one can look in, or nil
-- when there is nothing to open.
function Containers.open(part: BasePart): number?
	local box = boxOf(part)
	if box == nil or not isShut(box) then
		return nil
	end
	local first, began = box.kind.first, os.clock()
	local last = first[#first].after
	FreeHand.reach("pull", function(): Vector3
		-- On the first handle until the next one is due.
		local t = os.clock() - began
		local spot = Vector3.zero
		for i, now in first do
			local leaf = box.kind.leaves[now.leaf]
			local handle = frame(box, leaf) * (leaf.handle * box.scale)
			local share = if i == 1 then 1 else math.clamp((t - now.after + 0.2) / 0.2, 0, 1)
			spot = spot:Lerp(handle, share * share * (3 - 2 * share))
		end
		return spot
	end, nil, nil, last + HOLDS)
	return box.kind.ready
end

function Containers.start()
	Net.event("ContainerShows").OnClientEvent:Connect(function(model: Model?, list: { Shown })
		local box = model and boxes[model]
		if box then
			show(box, list)
		elseif model then
			early[model] = list
		end
	end)
	CollectionService:GetInstanceAddedSignal(Layout.TAG):Connect(add)
	CollectionService:GetInstanceRemovedSignal(Layout.TAG):Connect(function(model)
		boxes[model] = nil
	end)
	for _, model in CollectionService:GetTagged(Layout.TAG) do
		add(model)
	end
	RunService.RenderStepped:Connect(step)
end

return Containers
