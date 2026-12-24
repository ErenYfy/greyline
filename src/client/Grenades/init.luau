--!strict
-- Throwing: hold the key to pull the pin, let go to throw, with the aim button
-- held for a short toss. Also draws every grenade in the air.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Bangs = require("@self/Bangs")
local Ears = require("./Ears")
local Flight = require(ReplicatedStorage.Shared.Grenades.Flight)
local GunController = require("./GunController")
local HandPose = require(ReplicatedStorage.Shared.View.HandPose)
local HandSounds = require(ReplicatedStorage.Shared.HandSounds)
local Input = require("./Input")
local ItemView = require("./ItemView")
local Kinds = require(ReplicatedStorage.Shared.Grenades)
local Net = require(ReplicatedStorage.Shared.Net)
local Sfx = require("./Sfx")

local Grenades = {}

local LABEL_TIME = 2.5
local TUMBLE = Vector3.new(9, 3, 5) -- radians per second in the air

type Hand = {
	kind: Kinds.Grenade,
	view: ItemView.ItemView,
	pulledAt: number,
	thrownAt: number?,
	toss: boolean,
	sent: boolean,
	pinOut: boolean,
}
type Flying = {
	kind: Kinds.Grenade,
	flight: Flight.Flight,
	view: ItemView.ItemView,
	turn: CFrame,
	bounces: number,
}

local hand: Hand? = nil
local flying: { [number]: Flying } = {}
local label: TextLabel
local labelUntil = 0

local function cast(from: Vector3, move: Vector3): RaycastResult?
	local params = RaycastParams.new()
	params.CollisionGroup = "Debris"
	params.RespectCanCollide = true
	return workspace:Raycast(from, move, params)
end

local function putAway()
	if hand then
		hand.view:destroy()
		hand = nil
	end
	GunController.stow("grenade", false)
end

local function stepHand(h: Hand, now: number)
	if h.thrownAt == nil then
		local progress = math.min(1, (now - h.pulledAt) / Kinds.PULL)
		local pose = HandPose.pull(progress, h.kind.middle)
		if progress >= HandPose.RING_OFF and not h.pinOut then
			h.pinOut = true
			Sfx.at(HandSounds.pin, workspace.CurrentCamera.CFrame.Position, 0.6, 60)
		end
		h.view:show(pose)
		if progress >= 1 and not Input.held("grenade") then
			h.thrownAt = now
			h.toss = Input.held("aim")
		end
		return
	end
	local since = now - h.thrownAt :: number
	local length = Kinds.RELEASE / HandPose.RELEASE
	if since >= Kinds.RELEASE and not h.sent then
		h.sent = true
		Net.event("GrenadeThrow"):FireServer(workspace.CurrentCamera.CFrame.LookVector, h.toss)
	end
	if since >= length then
		putAway()
		return
	end
	local pose = HandPose.throw(since / length, h.kind.middle, h.toss)
	if h.sent then
		pose.item = CFrame.new(0, -5000, 0)
	end
	h.view:show(pose)
end

local function stepFlying(f: Flying, dt: number)
	Flight.step(f.flight, dt, cast)
	if f.flight.bounces > f.bounces then
		f.bounces = f.flight.bounces
		Sfx.at(HandSounds.bounce, f.flight.position, 0.7, 120)
	end
	local share = if f.flight.resting then 0 else math.clamp(f.flight.velocity.Magnitude / 40, 0.05, 1)
	local spin = TUMBLE * dt * share
	f.turn *= CFrame.Angles(spin.X, spin.Y, spin.Z)
	f.view:place(CFrame.new(f.flight.position) * f.turn * CFrame.new(0, -f.kind.middle, 0))
end

local function showLabel(id: string?, count: number)
	local kind = id and Kinds.get(id)
	label.Text = if kind then `{kind.name}  ·  {count}` else "No grenades"
	labelUntil = os.clock() + LABEL_TIME
end

function Grenades.start()
	local player = Players.LocalPlayer
	local gui = Instance.new("ScreenGui")
	gui.Name = "Grenades"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = -1
	gui.Parent = player:WaitForChild("PlayerGui")
	label = Instance.new("TextLabel")
	label.AnchorPoint = Vector2.new(1, 1)
	label.Position = UDim2.new(1, -28, 1, -78)
	label.Size = UDim2.fromOffset(260, 20)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamMedium
	label.TextSize = 14
	label.TextColor3 = Color3.fromRGB(235, 235, 230)
	label.TextStrokeTransparency = 0.8
	label.TextXAlignment = Enum.TextXAlignment.Right
	label.Text = ""
	label.Parent = gui
	Ears.start()
	Bangs.start(gui)

	Input.onPressed("grenade", function()
		local _, gun = GunController.current()
		if hand == nil and not (gun and gun.reload) then
			Net.event("GrenadePull"):FireServer()
		end
	end)
	Input.onPressed("nextGrenade", function()
		Net.event("GrenadePick"):FireServer()
	end)
	Net.event("GrenadePick").OnClientEvent:Connect(showLabel)
	Net.event("GrenadePull").OnClientEvent:Connect(function(id: string?)
		local kind = id and Kinds.get(id)
		if kind == nil then
			-- Thrown, or dropped by dying: only the second leaves the hand mid-pull.
			if hand and hand.thrownAt == nil then
				putAway()
			end
			return
		end
		putAway()
		hand = {
			kind = kind,
			view = ItemView.held(kind.id),
			pulledAt = os.clock(),
			thrownAt = nil,
			toss = false,
			sent = false,
			pinOut = false,
		}
		GunController.stow("grenade", true)
	end)
	Net.event("GrenadeFly").OnClientEvent
		:Connect(function(number: number, id: string, position: Vector3, velocity: Vector3)
			local kind = Kinds.get(id)
			if kind == nil then
				return
			end
			local view = ItemView.world(id)
			for _, piece in { "Item_Clip", "Item_Ring", "Item_Lever" } do
				view:hide(piece)
			end
			Sfx.at(HandSounds.lever, position, 0.5, 80)
			flying[number] = {
				kind = kind,
				flight = Flight.new(position, velocity),
				view = view,
				turn = CFrame.new(),
				bounces = 0,
			}
		end)
	Net.event("GrenadeBang").OnClientEvent:Connect(function(number: number, id: string, position: Vector3)
		local live, kind = flying[number], Kinds.get(id)
		flying[number] = nil
		if live then
			if kind and kind.kind == "smoke" then
				-- The can lies there as long as it smokes.
				live.view:place(CFrame.new(position) * live.turn * CFrame.new(0, -kind.middle, 0))
				task.delay((kind.smoke :: Kinds.Smoke).seconds, function()
					live.view:destroy()
				end)
			else
				live.view:destroy()
			end
		end
		if kind then
			Bangs.play(kind, position)
		end
	end)
	player.CharacterAdded:Connect(function()
		putAway()
		Bangs.reset()
	end)
	RunService:BindToRenderStep("Grenades", Enum.RenderPriority.Camera.Value + 2, function(dt)
		local now = os.clock()
		if hand then
			stepHand(hand, now)
		end
		for _, f in flying do
			stepFlying(f, dt)
		end
		label.TextTransparency = math.clamp((now - labelUntil) / 0.4 + 1, 0, 1)
	end)
end

return Grenades
