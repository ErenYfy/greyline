--!strict
-- Shows the raid's clock, ways out and result, and names above squad mates.
-- Raid/HudLayout decides what it looks like.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Extracts = require(ReplicatedStorage.Shared.Raid.Extracts)
local HudLayout = require(ReplicatedStorage.Shared.Raid.HudLayout)
local Input = require("./Input")
local Interact = require("./Interact")
local InventoryClient = require("./InventoryClient")
local InventoryScreen = require("./InventoryScreen")
local Net = require(ReplicatedStorage.Shared.Net)
local Rules = require(ReplicatedStorage.Shared.Raid.Rules)
local SheetView = require("./SheetView")

local RaidHud = {}

local SHOW = 8 -- seconds the clock stays up
local START_SHOW = 15 -- longer when the raid begins

type State = {
	phase: "waiting" | "running" | "over",
	here: number,
	expected: number,
	endsAt: number?,
	exits: { { id: string, position: Vector3, open: boolean } },
	squad: { number },
}

local player = Players.LocalPlayer
local state: State = { phase = "waiting", here = 0, expected = 1, endsAt = nil, exits = {}, squad = {} }
local exit: any = nil
local result: any = nil
local showUntil = 0
local tags: { [Player]: BillboardGui } = {}

local function now(): number
	return workspace:GetServerTimeNow()
end

local function middle(): BasePart?
	local character = player.Character
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function carries(): boolean
	local def = exit and Extracts.get(exit.id)
	local person = InventoryClient.person()
	return def ~= nil and person ~= nil and Extracts.has(def, person)
end

local function tag(mate: Player, head: BasePart): BillboardGui
	local gui = Instance.new("BillboardGui")
	gui.Name = "SquadTag"
	gui.AlwaysOnTop = true
	gui.Size = UDim2.fromOffset(160, 18)
	gui.StudsOffsetWorldSpace = Vector3.new(0, 1.6, 0)
	gui.Adornee = head
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.GothamMedium
	label.TextSize = 13
	label.TextColor3 = Color3.fromRGB(134, 178, 128)
	label.TextStrokeTransparency = 0.6
	label.Text = mate.DisplayName
	label.Parent = gui
	gui.Parent = player:FindFirstChild("PlayerGui")
	return gui
end

-- Everyone looks alike, so squad mates carry their name.
local function tagSquad()
	for _, mate in Players:GetPlayers() do
		local character = mate.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local head = character and character:FindFirstChild("Head") :: BasePart?
		local wanted = mate ~= player
			and table.find(state.squad, mate.UserId) ~= nil
			and head
			and humanoid
			and humanoid.Health > 0
		local old = tags[mate]
		if old and (not wanted or old.Adornee ~= head) then
			old:Destroy()
			tags[mate] = nil
		end
		if wanted and head and tags[mate] == nil then
			tags[mate] = tag(mate, head)
		end
	end
	for mate, gui in tags do
		if mate.Parent == nil then
			gui:Destroy()
			tags[mate] = nil
		end
	end
end

local function showFor(seconds: number)
	showUntil = math.max(showUntil, os.clock() + seconds)
end

function RaidHud.start()
	local gui = Instance.new("ScreenGui")
	gui.Name = "Raid"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 20 -- the result covers an open inventory
	gui.Parent = player:WaitForChild("PlayerGui")
	local view = SheetView.new(gui)

	Net.event("RaidState").OnClientEvent:Connect(function(new: State)
		if new.phase == "running" and #new.exits > 0 and (state.phase ~= "running" or result) then
			showFor(START_SHOW)
		end
		state, result = new, nil
	end)
	Net.event("RaidExit").OnClientEvent:Connect(function(new: any)
		exit = new
	end)
	Net.event("RaidResult").OnClientEvent:Connect(function(new: any)
		exit, result = nil, new
		InventoryScreen.close()
	end)

	Input.onPressed("raid", function()
		if os.clock() < showUntil then
			showUntil = 0
		else
			showFor(SHOW)
		end
	end)
	Input.onPressed("interact", function()
		if result then
			Net.event("RaidLeave"):FireServer()
		elseif exit and not Interact.busy() and carries() then
			Net.event("RaidUse"):FireServer()
		end
	end)

	local before = math.huge
	local waited = 1
	RunService.RenderStepped:Connect(function(dt)
		local left = if state.endsAt then state.endsAt - now() else math.huge
		for _, warn in Rules.WARN do
			if before > warn and left <= warn then
				showFor(SHOW)
			end
		end
		before = left
		local root = middle()
		local size = gui.AbsoluteSize
		view:draw(HudLayout.solve({
			width = size.X,
			height = size.Y,
			now = now(),
			phase = state.phase,
			here = state.here,
			expected = state.expected,
			endsAt = state.endsAt,
			exits = state.exits,
			showing = os.clock() < showUntil,
			me = root and root.Position,
			exit = exit,
			has = exit ~= nil and carries(),
			result = result,
		}))
		waited += dt
		if waited >= 0.5 then
			waited = 0
			tagSquad()
		end
	end)
end

return RaidHud
