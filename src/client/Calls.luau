--!strict
-- Calls to the squad. The middle mouse button points at something, twice warns
-- of an enemy, Y asks for help and U calls the others over.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Calls = require(ReplicatedStorage.Shared.Raid.Calls)
local Input = require("./Input")
local MenuSounds = require("./MenuSounds")
local Net = require(ReplicatedStorage.Shared.Net)
local Style = require(ReplicatedStorage.Shared.Menu.Style)

local SquadCalls = {}

local TWICE = 0.3 -- seconds between two presses that count as one warning
local LOOT = 6 -- studs from the point to something that can be searched

local player = Players.LocalPlayer
local list: { Calls.Call } = {}
local labels: { TextLabel } = {}
local pressedAt = -10
local pending = 0

local function pointed(): Vector3?
	local camera = workspace.CurrentCamera
	if camera == nil then
		return nil
	end
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = { player.Character :: any, camera }
	local look = camera.CFrame.LookVector * (Calls.REACH - 20)
	local result = workspace:Raycast(camera.CFrame.Position, look, params)
	return result and result.Position
end

local function isLoot(at: Vector3): boolean
	for _, part in CollectionService:GetTagged("Loot") do
		if part:IsA("BasePart") and (part.Position - at).Magnitude < LOOT then
			return true
		end
	end
	return false
end

local function send(kind: Calls.Kind, at: Vector3?)
	Net.event("SquadCall"):FireServer(kind, at)
end

local function point()
	local at = pointed()
	local now = os.clock()
	pending += 1
	if at == nil then
		return
	elseif now - pressedAt < TWICE then
		pressedAt = -10
		send("enemy", at)
		return
	end
	pressedAt = now
	-- Wait whether a second press makes it a warning.
	local this = pending
	task.delay(TWICE, function()
		if pending == this then
			send(if isLoot(at) then "loot" else "look", at)
		end
	end)
end

local function colour(kind: Calls.Kind): Color3
	local c = if kind == "enemy" or kind == "help" then Style.bad else Style.text
	return Color3.fromRGB(c[1], c[2], c[3])
end

local function name(id: number): string
	local who = Players:GetPlayerByUserId(id)
	return if who == player then "You" elseif who then who.DisplayName else "Squad"
end

local function draw(gui: ScreenGui)
	local camera = workspace.CurrentCamera
	Calls.pass(list, os.clock())
	for i = 1, math.max(#list, #labels) do
		local call, label = list[i], labels[i]
		if call and camera then
			if label == nil then
				label = Instance.new("TextLabel")
				label.AnchorPoint = Vector2.new(0.5, 0.5)
				label.Size = UDim2.fromOffset(200, 34)
				label.BackgroundTransparency = 1
				label.FontFace = Font.new(Style.font, Enum.FontWeight.Bold)
				label.TextSize = 16
				label.TextStrokeTransparency = 0.5
				label.Parent = gui
				labels[i] = label
			end
			local size = camera.ViewportSize
			local seen = camera.CFrame:PointToObjectSpace(call.position + Vector3.new(0, 1, 0))
			local x, y = Calls.place(seen, camera.FieldOfView, size.X, size.Y)
			local words, far = Calls.text(call, name(call.who), camera.CFrame.Position)
			label.Position = UDim2.fromOffset(x, y)
			label.Text = `{words}\n{far}`
			label.TextColor3 = colour(call.kind)
			label.Visible = true
		elseif label then
			label.Visible = false
		end
	end
end

function SquadCalls.start()
	local gui = Instance.new("ScreenGui")
	gui.Name = "SquadCalls"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.Parent = player:WaitForChild("PlayerGui")
	Input.onPressed("point", point)
	Input.onPressed("callHelp", function()
		send("help")
	end)
	Input.onPressed("callCome", function()
		send("come")
	end)
	Net.event("SquadCall").OnClientEvent:Connect(function(kind: Calls.Kind, who: number, position: Vector3)
		Calls.add(list, { kind = kind, who = who, position = position, at = os.clock() })
		MenuSounds.play("menu/notice")
	end)
	player.CharacterAdded:Connect(function()
		table.clear(list)
	end)
	RunService.RenderStepped:Connect(function()
		draw(gui)
	end)
end

return SquadCalls
