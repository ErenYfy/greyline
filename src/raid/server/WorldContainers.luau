--!strict
-- Crates, loose items and bodies in the raid. Each one is a server-side grid
-- with a world part. Players open them with a ProximityPrompt; the server
-- checks distance on every move, so a client can't loot from across the map.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Grid = require(ReplicatedStorage.Shared.Grid)
local Items = require(ReplicatedStorage.Shared.Items)
local Net = require(ReplicatedStorage.Shared.Net)
local Types = require(ReplicatedStorage.Shared.Types)

local REACH = 12 -- studs from the player's root to the container part

export type Container = {
	id: string,
	title: string,
	grid: Types.GridState,
	part: BasePart,
	viewers: { [Player]: boolean },
	-- Loose items vanish once empty.
	removeWhenEmpty: boolean,
}

local WorldContainers = {}

local containers: { [string]: Container } = {}
local openBy: { [Player]: string } = {}
local folder = Instance.new("Folder")
folder.Name = "Containers"
folder.Parent = Workspace

local function canReach(player: Player, c: Container): boolean
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if root == nil or humanoid == nil or humanoid.Health <= 0 then
		return false
	end
	return (root.Position - c.part.Position).Magnitude <= REACH
end

local function refresh(c: Container)
	for viewer in c.viewers do
		if openBy[viewer] == c.id and canReach(viewer, c) then
			Net.fireClient("ContainerOpened", viewer, c.id, c.title, c.grid)
		else
			c.viewers[viewer] = nil
		end
	end
	if c.removeWhenEmpty and Grid.count(c.grid) == 0 then
		WorldContainers.remove(c.id)
	end
end

function WorldContainers.close(player: Player)
	local id = openBy[player]
	if id == nil then
		return
	end
	openBy[player] = nil
	local c = containers[id]
	if c ~= nil then
		c.viewers[player] = nil
	end
	Net.fireClient("ContainerClosed", player, id)
end

function WorldContainers.open(player: Player, id: string)
	local c = containers[id]
	if c == nil or not canReach(player, c) then
		return
	end
	WorldContainers.close(player)
	openBy[player] = id
	c.viewers[player] = true
	Net.fireClient("ContainerOpened", player, id, c.title, c.grid)
end

function WorldContainers.create(
	title: string,
	part: BasePart,
	width: number,
	height: number,
	actionText: string,
	removeWhenEmpty: boolean
): Container
	local id = HttpService:GenerateGUID(false)
	local c: Container = {
		id = id,
		title = title,
		grid = Grid.new(width, height),
		part = part,
		viewers = {},
		removeWhenEmpty = removeWhenEmpty,
	}
	containers[id] = c
	part:SetAttribute("ContainerId", id)
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = actionText
	prompt.ObjectText = title
	prompt.HoldDuration = if removeWhenEmpty then 0 else 0.6
	prompt.MaxActivationDistance = REACH - 2
	prompt.RequiresLineOfSight = true
	prompt.Parent = part
	prompt.Triggered:Connect(function(player)
		WorldContainers.open(player, id)
	end)
	part.Parent = folder
	return c
end

function WorldContainers.remove(id: string)
	local c = containers[id]
	if c == nil then
		return
	end
	containers[id] = nil
	for viewer in c.viewers do
		if openBy[viewer] == id then
			openBy[viewer] = nil
			Net.fireClient("ContainerClosed", viewer, id)
		end
	end
	c.part:Destroy()
end

-- Inventory.Context world lookup: only the container this player has open, and only within reach.
function WorldContainers.resolver(player: Player): (string) -> Types.GridState?
	return function(id: string): Types.GridState?
		local c = containers[id]
		if c == nil or openBy[player] ~= id or not canReach(player, c) then
			return nil
		end
		return c.grid
	end
end

function WorldContainers.openId(player: Player): string?
	return openBy[player]
end

-- After a move touching a world container, push its new contents to everyone viewing it.
function WorldContainers.changed(id: string)
	local c = containers[id]
	if c ~= nil then
		refresh(c)
	end
end

-- Fill a container with server-created items.
function WorldContainers.fill(c: Container, items: { Types.ItemInstance })
	for _, item in items do
		if Items.get(item.defId) ~= nil then
			Grid.autoPlace(c.grid, item)
		end
	end
end

function WorldContainers.start()
	Players.PlayerRemoving:Connect(function(player)
		WorldContainers.close(player)
	end)
	-- Close containers players have walked away from.
	task.spawn(function()
		while true do
			task.wait(0.5)
			for player, id in openBy do
				local c = containers[id]
				if c == nil or not canReach(player, c) then
					WorldContainers.close(player)
				end
			end
		end
	end)
end

return WorldContainers
