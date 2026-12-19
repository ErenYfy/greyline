--!strict
-- Crates, loose items and bodies in the raid. Each one is a server-side grid
-- with a world part. Players open them with a ProximityPrompt; the server
-- checks distance (and line of sight when opening) on every move, so a client
-- can't loot from across the map or through a wall.
--
-- Search time: in crates and bodies every item starts hidden. While a player
-- keeps the container open the server reveals items one by one (SearchState);
-- each player searches on their own, and what they found stays found if they
-- close and reopen. Hidden items are sent as footprint-only placeholders and
-- can't be taken or moved. Items a player puts in are revealed to that player.
-- Loose items on the floor are visible to everyone (nothing to search).

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Grid = require(ReplicatedStorage.Shared.Grid)
local Items = require(ReplicatedStorage.Shared.Items)
local Net = require(ReplicatedStorage.Shared.Net)
local SearchState = require(ReplicatedStorage.Shared.SearchState)
local Types = require(ReplicatedStorage.Shared.Types)

local REACH = 12 -- studs from the player's root to the container part
local SEARCH_TICK = 0.1

export type Container = {
	id: string,
	title: string,
	grid: Types.GridState,
	part: BasePart,
	viewers: { [Player]: boolean },
	-- Loose items vanish once empty.
	removeWhenEmpty: boolean,
	-- Items must be searched for (crates and bodies; not loose items).
	searchable: boolean,
	-- Per-player search progress. Kept after closing so a search can resume.
	search: { [Player]: SearchState.State },
	-- A locked stash can't be opened until Locks unlocks it.
	locked: boolean,
}

local WorldContainers = {}

local containers: { [string]: Container } = {}
local openBy: { [Player]: string } = {}
local folder = Instance.new("Folder")
folder.Name = "Containers"
folder.Parent = Workspace

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if root == nil or humanoid == nil or humanoid.Health <= 0 then
		return nil
	end
	return root
end

local function canReach(player: Player, c: Container): boolean
	local root = rootOf(player)
	return root ~= nil and (root.Position - c.part.Position).Magnitude <= REACH
end

-- Nothing solid between the player's head and the container (walls, closed doors).
local function canSee(player: Player, c: Container): boolean
	local character = player.Character
	local root = rootOf(player)
	if character == nil or root == nil then
		return false
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character }
	params.RespectCanCollide = true
	local eye = root.Position + Vector3.new(0, 1.5, 0)
	local hit = Workspace:Raycast(eye, c.part.Position - eye, params)
	return hit == nil or hit.Instance == c.part or hit.Instance:IsDescendantOf(c.part)
end

local function stateFor(c: Container, player: Player): SearchState.State
	local existing = c.search[player]
	if existing ~= nil then
		return existing
	end
	local s = SearchState.new()
	c.search[player] = s
	return s
end

-- What one player may see of a container right now.
local function viewFor(c: Container, player: Player): SearchState.View
	local s = stateFor(c, player)
	if not c.searchable then
		-- Loose items: everything is visible, including items dropped later.
		for uid in c.grid.entries do
			SearchState.reveal(s, uid)
		end
	end
	return SearchState.view(s, c.grid)
end

local function sendProgress(c: Container, player: Player)
	local revealed, total = SearchState.counts(stateFor(c, player), c.grid)
	Net.fireClient("SearchProgress", player, c.id, revealed, total)
end

local function send(c: Container, player: Player)
	Net.fireClient("ContainerOpened", player, c.id, c.title, viewFor(c, player))
	if c.searchable then
		sendProgress(c, player)
	end
end

local function refresh(c: Container)
	for viewer in c.viewers do
		if openBy[viewer] == c.id and canReach(viewer, c) then
			SearchState.prune(stateFor(c, viewer), c.grid)
			send(c, viewer)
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
	if c == nil or c.locked or not canReach(player, c) or not canSee(player, c) then
		return
	end
	WorldContainers.close(player)
	openBy[player] = id
	c.viewers[player] = true
	send(c, player)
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
		searchable = not removeWhenEmpty,
		search = {},
		locked = false,
	}
	containers[id] = c
	part:SetAttribute("ContainerId", id)
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "SearchPrompt"
	prompt.KeyboardKeyCode = Enum.KeyCode.F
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

function WorldContainers.get(id: string): Container?
	return containers[id]
end

-- Locked stashes: no search prompt and no opening until unlocked.
function WorldContainers.setLocked(id: string, locked: boolean)
	local c = containers[id]
	if c == nil then
		return
	end
	c.locked = locked
	local prompt = c.part:FindFirstChild("SearchPrompt")
	if prompt ~= nil and prompt:IsA("ProximityPrompt") then
		prompt.Enabled = not locked
	end
	if locked then
		for viewer in c.viewers do
			WorldContainers.close(viewer)
		end
	end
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
		if c == nil or c.locked or openBy[player] ~= id or not canReach(player, c) then
			return nil
		end
		return c.grid
	end
end

-- Inventory.Context canTake: only items this player has found by searching.
function WorldContainers.canTake(player: Player): (string, string) -> boolean
	return function(id: string, uid: string): boolean
		local c = containers[id]
		if c == nil or c.grid.entries[uid] == nil then
			return false
		end
		return not c.searchable or SearchState.isRevealed(stateFor(c, player), uid)
	end
end

-- Inventory.Context onPut: the player who puts an item in has seen it.
function WorldContainers.onPut(player: Player): (string, Types.ItemInstance) -> ()
	return function(id: string, item: Types.ItemInstance)
		local c = containers[id]
		if c ~= nil then
			SearchState.reveal(stateFor(c, player), item.uid)
		end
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

-- Reveal items for everyone searching right now.
local function searchTick(dt: number)
	for player, id in openBy do
		local c = containers[id]
		if c == nil or not c.searchable then
			continue
		end
		if SearchState.advance(stateFor(c, player), c.grid, dt) > 0 then
			send(c, player)
		end
	end
end

function WorldContainers.start()
	Players.PlayerRemoving:Connect(function(player)
		WorldContainers.close(player)
		for _, c in containers do
			c.search[player] = nil
		end
	end)
	-- Close containers players have walked away from.
	task.spawn(function()
		while true do
			task.wait(0.5)
			for player, id in openBy do
				local c = containers[id]
				if c == nil or c.locked or not canReach(player, c) then
					WorldContainers.close(player)
				end
			end
		end
	end)
	task.spawn(function()
		local last = os.clock()
		while true do
			task.wait(SEARCH_TICK)
			local now = os.clock()
			searchTick(now - last)
			last = now
		end
	end)
end

return WorldContainers
