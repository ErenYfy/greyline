--!strict
-- The town's main switch (server/Mains): offers to throw it, moves its lever and
-- its two small lamps, and lets the town's lamps flicker when their power comes.
--
-- What it looks like comes with the map: a model tagged MainsBoard with the
-- pieces Lever, LampRed, LampGreen and Area1 to Area5. The lever turns around its
-- pivot by its attribute `Down`, or the board's (degrees, around X).
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Ease = require(ReplicatedStorage.Shared.Core.Ease)
local FreeHand = require("./FreeHand")
local Interact = require("./Interact")
local Net = require(ReplicatedStorage.Shared.Net)
local Rules = require(ReplicatedStorage.Shared.Raid.Mains)
local Sfx = require("./Sfx")
local Sounds = require(ReplicatedStorage.Shared.Sounds)

local Mains = {}

local CONE = math.cos(math.rad(28))
local GRAB, SWING = 0.4, 0.8 -- seconds until the hand has the lever, and until it is down
local DOWN = 110 -- degrees, when the model says nothing
local SEEN = 160 -- studs from which a lamp's flicker is shown
local BESIDE = 9 -- studs from an electric door to the box that shows its state
local FRESH = 2 -- seconds; one that got its power before that simply burns

local GLOW = 8 -- studs that a small lamp on the board lights up
local COLORS: { [string]: Color3 } =
	{ LampRed = Color3.fromRGB(255, 58, 40), LampGreen = Color3.fromRGB(80, 255, 110) }
local WARM = Color3.fromRGB(255, 190, 110)

-- What a burning lamp looks like when it's off.
local offs: { [BasePart]: { color: Color3, picture: string, paint: SurfaceAppearance? } } = {}
local rests: { [PVInstance]: CFrame } = {}

local function thrown(): number?
	local switch = CollectionService:GetTagged("MainsSwitch")[1]
	local on = switch and switch:GetAttribute("On")
	return if type(on) == "number" then on else nil
end

local function since(at: number): number
	return workspace:GetServerTimeNow() - at
end

-- Until `takes` seconds have gone by since `at`.
local function follow(at: number, takes: number, show: (since: number) -> ())
	local moving: RBXScriptConnection
	moving = RunService.RenderStepped:Connect(function()
		local now = since(at)
		show(now)
		if now >= takes then
			moving:Disconnect()
		end
	end)
end

-- A lamp that is off shows its painted glass. That would swallow the glow, so one
-- that burns loses its picture and lights up what is right beside it.
local function burn(lamp: Instance?, on: boolean)
	if not lamp or not lamp:IsA("BasePart") then
		return
	end
	local old = offs[lamp]
	if on and not old then
		local paint = lamp:FindFirstChildWhichIsA("SurfaceAppearance")
		offs[lamp] = {
			color = lamp.Color,
			picture = if lamp:IsA("MeshPart") then lamp.TextureID else "",
			paint = paint,
		}
		if paint then
			paint.Parent = nil
		end
		if lamp:IsA("MeshPart") then
			lamp.TextureID = ""
		end
		lamp.Color = COLORS[lamp.Name] or WARM
	elseif not on and old then
		offs[lamp] = nil
		lamp.Color = old.color
		if lamp:IsA("MeshPart") then
			lamp.TextureID = old.picture
		end
		if old.paint then
			old.paint.Parent = lamp
		end
	end
	lamp.Material = if on then Enum.Material.Neon else Enum.Material.SmoothPlastic
	local light = lamp:FindFirstChildWhichIsA("Light")
	if light == nil and on and COLORS[lamp.Name] then
		local new = Instance.new("PointLight")
		new.Range, new.Brightness, new.Shadows, new.Color = GLOW, 1.2, false, COLORS[lamp.Name]
		new.Parent = lamp
		light = new
	end
	if light then
		light.Enabled = on
	end
end

local function board(model: Instance)
	-- The lever's own pieces may be called Lever as well.
	local lever = model:FindFirstChild("Lever") or model:FindFirstChild("Lever", true)
	local red, green = model:FindFirstChild("LampRed", true), model:FindFirstChild("LampGreen", true)
	local on = thrown()
	if lever and lever:IsA("PVInstance") then
		rests[lever] = rests[lever] or lever:GetPivot()
		local rest = rests[lever]
		local down = lever:GetAttribute("Down") or model:GetAttribute("Down")
		local turn = math.rad(if type(down) == "number" then down else DOWN)
		local function place(now: number)
			lever:PivotTo(rest * CFrame.Angles(turn * Ease.ramp(now, GRAB, SWING), 0, 0))
		end
		if on then
			follow(on, SWING, place)
		else
			lever:PivotTo(rest)
		end
	end
	burn(red, on == nil)
	burn(green, on ~= nil)
	for i, middle in Rules.AREAS do
		local area = model:FindFirstChild(`Area{i}`, true)
		burn(area, false)
		if on and area and model:IsA("PVInstance") then
			local wait = Rules.after((middle - model:GetPivot().Position).Magnitude, 0.5) - since(on)
			task.delay(math.max(0, wait), function()
				burn(area, thrown() == on)
			end)
		end
	end
	-- It hums while there is power (client/Hums).
	model:SetAttribute("Sound", "mains")
	model:SetAttribute("On", on ~= nil)
	model:AddTag("Hum")
end

-- The box beside an electric door shows whether its lock has let go.
local function box(model: Instance)
	if not model:IsA("Model") then
		return
	end
	local here, near: Instance?, nearest = model:GetPivot().Position, nil, BESIDE
	for _, door in CollectionService:GetTagged("Door") do
		local hinge = door:GetAttribute("Hinge")
		if door:GetAttribute("Mains") and typeof(hinge) == "CFrame" then
			local far = (hinge.Position - here).Magnitude
			if far < nearest then
				near, nearest = door, far
			end
		end
	end
	local door = near
	if door == nil then
		return
	end
	local function changed()
		local shut = door:GetAttribute("Locked") == true
		burn(model:FindFirstChild("LampRed", true), shut)
		burn(model:FindFirstChild("LampGreen", true), not shut)
	end
	door:GetAttributeChangedSignal("Locked"):Connect(changed)
	changed()
end

local function boxes(door: Instance)
	if door:GetAttribute("Mains") then
		for _, model in CollectionService:GetTagged("MainsLock") do
			box(model)
		end
	end
end

local function lamp(part: Instance)
	local fed, camera = part:GetAttribute("Fed"), workspace.CurrentCamera
	if not part:IsA("BasePart") or type(fed) ~= "number" or since(fed) > FRESH or camera == nil then
		return
	elseif (part.Position - camera.CFrame.Position).Magnitude > SEEN then
		return
	end
	local usual: { [any]: number } = {}
	for _, shine in part:GetChildren() do
		if shine:IsA("Light") or shine:IsA("BillboardGui") then
			usual[shine] = shine.Brightness
		end
	end
	if not part:GetAttribute("Plain") then
		local new = Sounds.takes("power/lamp")
		if #new > 0 then
			Sfx.at(new, part.Position, 0.5, 70)
		else
			Sfx.at(Sounds.takes("work/switch"), part.Position, 0.35, 45)
		end
	end
	follow(fed, Rules.FLICKER, function(now)
		for shine, bright in usual do
			shine.Brightness = bright * Rules.flicker(now)
		end
	end)
end

local function offer(): Interact.Offer?
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local switch = CollectionService:GetTagged("MainsSwitch")[1] :: BasePart?
	local camera = workspace.CurrentCamera
	if root == nil or switch == nil or camera == nil or thrown() then
		return nil
	end
	local way = switch.Position - camera.CFrame.Position
	if
		(switch.Position - root.Position).Magnitude > Rules.REACH - 1
		or way.Unit:Dot(camera.CFrame.LookVector) < CONE
	then
		return nil
	end
	return {
		text = "[F]  Switch the town's power on",
		use = function()
			if FreeHand.kind() ~= "pull" then
				FreeHand.reach("pull", switch.Position, nil, function()
					Net.event("MainsThrow"):FireServer()
				end)
			end
		end,
	}
end

local function listen(switch: Instance)
	local function changed()
		for _, model in CollectionService:GetTagged("MainsBoard") do
			board(model)
		end
		local on = thrown()
		if on and since(on) < FRESH and switch:IsA("BasePart") then
			local at = switch.Position
			task.delay(GRAB, function()
				Sfx.at(Sounds.either("power/lever", "work/switch"), at, 0.6, 90)
			end)
			task.delay(SWING, function()
				Sfx.at(Sounds.either("power/relays", "doors/metal_close"), at, 0.7, Rules.LOUD)
			end)
		end
	end
	switch:GetAttributeChangedSignal("On"):Connect(changed)
	changed()
end

function Mains.start()
	Sfx.ready(Sounds.under("power/"))
	for _, switch in CollectionService:GetTagged("MainsSwitch") do
		listen(switch)
	end
	CollectionService:GetInstanceAddedSignal("MainsSwitch"):Connect(listen)
	CollectionService:GetInstanceAddedSignal("MainsBoard"):Connect(board)
	for _, model in CollectionService:GetTagged("MainsLock") do
		box(model)
	end
	CollectionService:GetInstanceAddedSignal("MainsLock"):Connect(box)
	CollectionService:GetInstanceAddedSignal("Door"):Connect(boxes) -- it may come after its box
	CollectionService:GetInstanceAddedSignal("MapLamp"):Connect(lamp)
	Interact.onOffer(offer)
end

return Mains
