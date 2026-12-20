--!strict
-- Hideout client: the stash and loadout screen with a Deploy button.
-- T opens the traders screen (TradersScreen.luau); T or Esc closes it.
-- Flea market, quests and squads join this screen in later phases.
-- Magazines can be loaded here too (timed on the server); Backspace cancels.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local ActionBar = require(ReplicatedStorage.Client.ActionBar)
local InventoryScreen = require(ReplicatedStorage.Client.InventoryScreen)
local Theme = require(ReplicatedStorage.Client.Theme)
local Toast = require(ReplicatedStorage.Client.Toast)
local Net = require(ReplicatedStorage.Shared.Net)
local TradersScreen = require(script.Parent.TradersScreen)

local player = Players.LocalPlayer
local gui = Theme.make("ScreenGui", {
	Name = "Hideout",
	IgnoreGuiInset = true,
	ResetOnSpawn = false,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	Parent = player:WaitForChild("PlayerGui"),
}) :: ScreenGui

local screen = InventoryScreen.new(gui, "", { trading = true })
screen:setVisible(true)

-- Below Roblox's top bar so the top-left buttons stay clear.
Theme.label("GREYLINE", 22, {
	Position = UDim2.fromOffset(24, 62),
	Size = UDim2.fromOffset(300, 28),
	FontFace = Theme.FontBold,
	TextColor3 = Theme.Colors.Accent,
	Parent = gui,
})

local deploy = Theme.make("TextButton", {
	Name = "Deploy",
	AnchorPoint = Vector2.new(1, 1),
	Position = UDim2.new(1, -40, 1, -24),
	Size = UDim2.fromOffset(240, 52),
	BackgroundColor3 = Theme.Colors.Accent,
	Text = "DEPLOY · HALVARD",
	TextSize = 18,
	FontFace = Theme.FontBold,
	TextColor3 = Theme.Colors.Background,
	AutoButtonColor = true,
	Parent = gui,
}) :: TextButton
Theme.corner(deploy, 2)

local deploying = false
deploy.Activated:Connect(function()
	if deploying then
		return
	end
	deploying = true
	deploy.Text = "DEPLOYING..."
	local ok, message = Net.request("Deploy")
	if message then
		Toast.show(message, 6)
	end
	if not ok then
		deploying = false
		deploy.Text = "DEPLOY · HALVARD"
	end
end)

local tradersButton = Theme.make("TextButton", {
	Name = "TradersButton",
	AnchorPoint = Vector2.new(1, 1),
	Position = UDim2.new(1, -296, 1, -24),
	Size = UDim2.fromOffset(180, 52),
	BackgroundColor3 = Theme.Colors.PanelLight,
	Text = "TRADERS  [T]",
	TextSize = 16,
	FontFace = Theme.FontBold,
	TextColor3 = Theme.Colors.Accent,
	AutoButtonColor = true,
	Parent = gui,
}) :: TextButton
Theme.corner(tradersButton, 2)
Theme.stroke(tradersButton, Theme.Colors.Accent)

local traders = TradersScreen.new(gui)

-- The stash screen hides behind the traders screen so its keys stay quiet.
local function showTraders(open: boolean)
	traders:setVisible(open)
	screen:setVisible(not open)
end
tradersButton.Activated:Connect(function()
	showTraders(not traders:isVisible())
end)

Toast.mount(gui)
ActionBar.mount(gui)

Net.on("InventoryUpdated", function(view)
	screen:setInventory(view)
	traders:setInventory(view)
end)
Net.on("Notify", function(text: string)
	Toast.show(text, 6)
end)
Net.on("ActionProgress", function(label: string?, seconds: number?)
	ActionBar.set(label, seconds)
end)
-- The hideout normally sends no health; the panel stays hidden until it does.
Net.on("HealthState", function(snap)
	screen:setHealth(snap)
end)

UserInputService.InputBegan:Connect(function(input, processed)
	if processed then
		return
	end
	if input.KeyCode == ActionBar.CANCEL_KEY and ActionBar.isActive() then
		Net.send("CancelAction")
	elseif input.KeyCode == TradersScreen.TOGGLE_KEY then
		showTraders(not traders:isVisible())
	elseif input.KeyCode == Enum.KeyCode.Escape and traders:isVisible() then
		showTraders(false)
	end
end)

local view = Net.request("GetInventory")
if view ~= nil then
	screen:setInventory(view)
	traders:setInventory(view)
end
