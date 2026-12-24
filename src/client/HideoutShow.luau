--!strict
-- Your own guns and trophies on their walls in the hideout, as they really look.
-- A model that isn't in the game is a warning and an empty place.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GunModel = require(ReplicatedStorage.Shared.GunModel)
local Guns = require(ReplicatedStorage.Shared.Guns)
local Gunsmith = require(ReplicatedStorage.Shared.Gunsmith)
local Hideout = require(ReplicatedStorage.Shared.Hideout)
local ItemView = require("./ItemView")
local Items = require(ReplicatedStorage.Shared.Items)
local Models = require("./Models")
local Pegs = require(ReplicatedStorage.Shared.Hideout.Pegs)
local Pieces = require(ReplicatedStorage.Shared.Gunsmith.Pieces)

local HideoutShow = {}

local LONG = 1.15 -- studs of a trophy's longest side: small things are shown bigger
local MOST = 3 -- times bigger

local seen: { Items.Item }? = nil -- the server sends a new list each time
local shown = ""
local folder: Folder? = nil

local function frame(peg: Pegs.Peg, turn: number): CFrame
	return CFrame.new(peg.at[1], peg.at[2], peg.at[3]) * CFrame.Angles(0, math.rad(peg.turn + turn), 0)
end

local function gun(item: Items.Item, peg: Pegs.Peg): Model?
	local def = Guns.get(item.id)
	local model = if def then GunModel.new(item.id, def.rig.pivots.Magazine, item) else nil
	if def == nil or model == nil then
		return nil
	end
	local fitted = item.parts and item.parts.magazine
	-- Barrel to the right. Its middle goes on the peg, not its grip.
	local at = frame(peg, -90)
	local low, high = Vector3.one * 100, Vector3.one * -100
	for i, part in model.parts do
		local middle, half = model.rest[i].Position, part.Size / 2
		low, high = low:Min(middle - half) :: Vector3, high:Max(middle + half) :: Vector3
	end
	if #model.parts > 0 then
		at *= CFrame.new(-(low + high) / 2)
	end
	model:pose(at, {}, if fitted then at * CFrame.new(def.rig.pivots.Magazine) else nil)
	return model.root
end

local function trophy(id: string, peg: Pegs.Peg): Model
	local view = ItemView.world(id)
	local size = view:size()
	local scale = math.clamp(LONG / math.max(size.X, size.Y, size.Z), 0.2, MOST)
	local root = (view :: any).root :: Model
	root:ScaleTo(scale)
	root:PivotTo(frame(peg, 180) + Vector3.new(0, size.Y * scale / 2, 0))
	return root
end

-- Hangs up what changed since the last time. Cheap to call every frame.
function HideoutShow.refresh(state: Hideout.State, root: Instance)
	if state.guns == seen then
		return
	end
	seen = state.guns
	local words = { `{Hideout.level(state, "guns")} {Hideout.level(state, "trophies")}` }
	for _, item in state.guns do
		table.insert(words, item.uid)
		for _, part in Gunsmith.layout(item).parts do
			table.insert(words, part.id)
		end
	end
	for _, id in state.shown do
		table.insert(words, id)
	end
	local now = table.concat(words, " ")
	if now == shown then
		return
	end
	-- All of them at once, when the last one has come.
	local names: { string } = {}
	for _, item in state.guns do
		for _, name in Pieces.needs(item.id, item) do
			table.insert(names, name)
		end
	end
	for _, id in state.shown do
		table.insert(names, `{Models.shelf(id)}/{id}`)
	end
	if not Models.here(names) then
		Models.with(names, function()
			seen = nil -- look again
		end)
		return
	end
	shown = now
	if folder then
		folder:Destroy()
	end
	local new = Instance.new("Folder")
	new.Name = "Shown"
	folder = new
	for i, peg in Pegs.guns(Hideout.level(state, "guns")) do
		local model = if state.guns[i] then gun(state.guns[i], peg) else nil
		if model then
			model.Parent = new
		end
	end
	for i, peg in Pegs.trophies(Hideout.level(state, "trophies")) do
		if state.shown[i] then
			trophy(state.shown[i], peg).Parent = new
		end
	end
	new.Parent = root
end

return HideoutShow
