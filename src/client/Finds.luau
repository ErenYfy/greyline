--!strict
-- Things a quest sends you for (Progress/QuestTypes, "fetch"): shows each where it
-- lies, to nobody but whoever has the quest, and takes it on the interact key.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Containers = require("./Containers")
local FreeHand = require("./FreeHand")
local Interact = require("./Interact")
local Layout = require(ReplicatedStorage.Shared.Map.Containers)
local Lying = require("./Lying")
local Net = require(ReplicatedStorage.Shared.Net)
local ProgressClient = require("./ProgressClient")
local Quests = require(ReplicatedStorage.Shared.Progress.Quests)
local Sight = require(ReplicatedStorage.Shared.Sight)
local Spots = require(ReplicatedStorage.Shared.Progress.Spots)

local Finds = {}

local EVERY = 0.4 -- seconds between looks at what there is to find
local SEES = 70 -- studs from which it is there to see
local FORGETS = 90
local BESIDE = 4 -- studs from a spot to the furniture it means
local REACH = Spots.REACH - 0.5 -- a little less than the server allows
local CONE = math.cos(math.rad(26))

type Find = {
	spot: string,
	item: string,
	name: string,
	mark: BasePart,
	box: Model?, -- the furniture it lies in
	part: BasePart?, -- or where it lies open
}

local finds: { [string]: Find } = {}

local function root(): BasePart?
	local character = Players.LocalPlayer.Character
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function boxAt(at: Vector3): Model?
	local best: Model?, least = nil, BESIDE
	for _, model in CollectionService:GetTagged(Layout.TAG) do
		local kind = Layout.get(model:GetAttribute("Kind"))
		local scale = model:GetAttribute("Scale")
		if kind and model:IsA("Model") then
			local middle = kind.middle * (if type(scale) == "number" then scale else 1)
			local away = ((model:GetPivot() * CFrame.new(middle)).Position - at).Magnitude
			if away < least then
				best, least = model, away
			end
		end
	end
	return best
end

local function remove(key: string)
	local find = finds[key]
	finds[key] = nil
	if find.part then
		find.part:Destroy()
	end
	if find.box then
		Containers.extra(find.box, nil)
	end
end

local function add(key: string, spot: Spots.Spot, item: string, name: string, mark: BasePart)
	local find: Find = { spot = spot.id, item = item, name = name, mark = mark }
	finds[key] = find
	if spot.inside then
		find.box = boxAt(mark.Position)
	end
	if find.box == nil then
		local part = Instance.new("Part")
		part.Name = "Find"
		part.Size = Vector3.one * 0.5
		part.Position = mark.Position
		part.Transparency = 1
		part.Anchored = true
		part.CanCollide, part.CanQuery, part.CanTouch = false, false, false
		part.Parent = workspace
		find.part = part
		Lying.put(part, item, nil, {})
	end
end

local function update()
	local body, progress = root(), ProgressClient.get()
	local wanted: { [string]: boolean } = {}
	for _, mark in if body and progress then CollectionService:GetTagged("QuestSpot") else {} do
		local id = mark:GetAttribute("Id")
		local spot = if type(id) == "string" then Spots.get(id) else nil
		if spot == nil or not mark:IsA("BasePart") then
			continue
		end
		local away = (mark.Position - (body :: BasePart).Position).Magnitude
		for _, step in Quests.finding(progress :: Quests.Progress, spot.id) do
			local task = step.quest.tasks[step.task]
			local key = `{step.quest.id} {step.task}`
			if task.kind == "fetch" and away < (if finds[key] then FORGETS else SEES) then
				wanted[key] = true
				if finds[key] == nil then
					add(key, spot, task.item, task.name, mark)
				end
			end
		end
	end
	for key, find in table.clone(finds) do
		if not wanted[key] or find.mark.Parent == nil then
			remove(key)
		elseif find.box then
			Containers.extra(find.box, find.item) -- the box may have come later
		end
	end
end

local function offer(): Interact.Offer?
	local body, camera = root(), workspace.CurrentCamera
	if body == nil then
		return nil
	end
	for _, find in finds do
		local at = find.mark.Position
		local seen = at - camera.CFrame.Position
		if
			(at - body.Position).Magnitude <= REACH
			and seen.Unit:Dot(camera.CFrame.LookVector) > CONE
			and (if find.box then Containers.isOpen(find.box) else Sight.reaches(body.Position, at))
		then
			return {
				text = `[F]  Take {find.name}`,
				use = function()
					FreeHand.reach("take", at, find.item)
					Net.event("QuestTake"):FireServer(find.spot)
				end,
			}
		end
	end
	return nil
end

function Finds.start()
	Interact.onFirst(offer)
	task.spawn(function()
		while true do
			update()
			task.wait(EVERY)
		end
	end)
end

return Finds
