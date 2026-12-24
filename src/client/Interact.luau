--!strict
-- Finds what the player is looking at or standing next to, shows one line for
-- it, and takes or searches it on the interact key.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Input = require("./Input")
local InventoryClient = require("./InventoryClient")
local Items = require(ReplicatedStorage.Shared.Items)
local Net = require(ReplicatedStorage.Shared.Net)
local Sight = require(ReplicatedStorage.Shared.Sight)
local Style = require(ReplicatedStorage.Shared.Menu.Style)

local Interact = {}

local REACH = 7 -- a little less than the server allows
local CONE = math.cos(math.rad(24))
local NEAR_FEET = 3.5 -- this close, looking at it isn't needed

-- Something else to do here, like a door. Things to take come first.
export type Offer = { text: string, use: () -> () }

local label: TextLabel
local offers: { () -> Offer? } = {}
local offered: Offer? = nil
local current: BasePart? = nil
local searchListeners: { () -> () } = {}

-- Every searchable thing in reach, nearest first.
function Interact.nearby(): { BasePart }
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root == nil then
		return {}
	end
	local found: { BasePart } = {}
	for _, part in CollectionService:GetTagged("Loot") do
		if
			part:IsA("BasePart")
			and (part.Position - root.Position).Magnitude <= REACH
			and Sight.reaches(root.Position, part.Position)
		then
			table.insert(found, part)
		end
	end
	table.sort(found, function(a: BasePart, b: BasePart): boolean
		return (a.Position - root.Position).Magnitude < (b.Position - root.Position).Magnitude
	end)
	return found
end

-- Whether the interact key is for something to take or search right now.
function Interact.busy(): boolean
	return current ~= nil or offered ~= nil
end

-- Asked all the time while there is nothing to take.
function Interact.onOffer(offer: () -> Offer?)
	table.insert(offers, offer)
end

-- Called when the player wants to open a container or a body.
function Interact.onSearch(listener: () -> ())
	table.insert(searchListeners, listener)
end

local function aimed(): BasePart?
	local camera = workspace.CurrentCamera
	local best: BasePart?, bestDot = nil, CONE
	for _, part in Interact.nearby() do
		local away = part.Position - camera.CFrame.Position
		local dot = away.Unit:Dot(camera.CFrame.LookVector)
		if dot > bestDot then
			best, bestDot = part, dot
		elseif best == nil and away.Magnitude < NEAR_FEET + 3 and dot > 0.5 then
			best = part
		end
	end
	return best
end

local function words(part: BasePart): string
	local id = part:GetAttribute("Item")
	local def = if type(id) == "string" then Items.get(id) else nil
	if def then
		return `[F]  Take {def.name}`
	end
	return if id == "@person" then "[F]  Search body" else "[F]  Search"
end

local function use()
	local part = current
	local uid = part and part:GetAttribute("Root")
	if part == nil and offered then
		offered.use()
		return
	end
	if part == nil or type(uid) ~= "string" then
		return
	end
	local id = part:GetAttribute("Item")
	if type(id) == "string" and Items.get(id) then
		-- One loose item: ask what's there, then take it.
		local connection: RBXScriptConnection
		connection = Net.event("InventoryRoot").OnClientEvent:Connect(function(got: string, root: Items.Item?)
			if got ~= uid then
				return
			end
			connection:Disconnect()
			local placed = root and root.grids and root.grids[1][1]
			if placed then
				InventoryClient.ask("pick", uid, placed.item.uid)
				InventoryClient.leave(uid)
			end
		end)
		task.delay(2, function()
			connection:Disconnect()
		end)
		InventoryClient.ask("look", uid)
		return
	end
	for _, listener in searchListeners do
		listener()
	end
end

function Interact.start()
	local gui = Instance.new("ScreenGui")
	gui.Name = "Interact"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	label = Instance.new("TextLabel")
	label.AnchorPoint = Vector2.new(0.5, 0)
	label.Position = UDim2.fromScale(0.5, 0.6)
	label.Size = UDim2.fromOffset(500, 24)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamMedium
	label.TextSize = 16
	label.TextColor3 = Color3.fromRGB(Style.text[1], Style.text[2], Style.text[3])
	label.TextStrokeTransparency = 0.7
	label.Visible = false
	label.Parent = gui
	Input.onPressed("interact", use)
	RunService.Heartbeat:Connect(function()
		current = if Input.inMenu() then nil else aimed()
		offered = nil
		for _, offer in offers do
			offered = offered or (if current or Input.inMenu() then nil else offer())
		end
		label.Visible = current ~= nil or offered ~= nil
		if current then
			label.Text = words(current)
		elseif offered then
			label.Text = offered.text
		end
	end)
end

return Interact
