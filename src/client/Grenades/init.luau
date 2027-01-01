--!strict
-- Throwing: hold the key to pull the pin, let go to throw, with the aim button
-- held for a short toss. Also draws every grenade in the air.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Arms = require("./Arms")
local Bangs = require("@self/Bangs")
local Ears = require("./Ears")
local Flight = require(ReplicatedStorage.Shared.Grenades.Flight)
local Glows = require("@self/Glows")
local GunController = require("./GunController")
local HandPose = require(ReplicatedStorage.Shared.View.HandPose)
local HandSounds = require(ReplicatedStorage.Shared.HandSounds)
local Input = require("./Input")
local ItemView = require("./ItemView")
local Kinds = require(ReplicatedStorage.Shared.Grenades)
local Net = require(ReplicatedStorage.Shared.Net)
local Own = require("./Own")
local Pool = require("./Effects/Pool")
local Sfx = require("./Sfx")

local Grenades = {}

local SPENT_TUBE = Color3.fromRGB(96, 118, 84)
local LABEL_TIME = 2.5
local SPENT = 20 -- seconds an empty flare or stick still lies there
local TUMBLE = Vector3.new(9, 3, 5) -- radians per second in the air

type Hand = {
	kind: Kinds.Grenade,
	view: ItemView.ItemView,
	pulledAt: number,
	thrownAt: number?,
	toss: boolean,
	sent: boolean,
	pinOut: boolean,
	glow: Glows.Own?, -- of a light, once it burns
}
type Flying = {
	kind: Kinds.Grenade,
	flight: Flight.Flight,
	view: ItemView.ItemView,
	turn: CFrame,
	bounces: number,
}

local hand: Hand? = nil
local arms = Arms.new()
local flying: { [number]: Flying } = {}
local label = ""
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
		if hand.glow then
			hand.glow:destroy()
		end
		hand = nil
	end
	GunController.stow("grenade", false)
end

local function stepHand(h: Hand, now: number, camera: Camera, dt: number)
	if h.thrownAt == nil then
		local progress = math.min(1, (now - h.pulledAt) / Kinds.wait(h.kind))
		local pose = HandPose.ready(h.kind, progress)
		local light = h.kind.light
		if progress >= (if light then light.lit else HandPose.RING_OFF) and not h.pinOut then
			h.pinOut = true
			if light then
				h.glow = Glows.own(h.kind)
				h.view:shine("Item_Tube", light.colour)
			else
				Sfx.at(HandSounds.pin, camera.CFrame.Position, 0.6, 60)
			end
		end
		local world = arms:step(camera, dt, pose.head)
		h.view:show(pose, world)
		if h.glow then
			h.glow:step(world * pose.item, now)
		end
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
		Net.event("GrenadeThrow"):FireServer(arms:look(camera), h.toss)
	end
	if since >= length then
		putAway()
		return
	end
	local pose = HandPose.throw(since / length, h.kind.middle, h.toss)
	if h.sent then
		pose.item = CFrame.new(0, -5000, 0)
	end
	local world = arms:step(camera, dt, pose.head)
	h.view:show(pose, world)
	if h.glow then
		h.glow:step(world * pose.item, now)
	end
end

local function stepFlying(f: Flying, dt: number)
	local before = f.flight.velocity.Magnitude
	Flight.step(f.flight, dt, cast)
	if f.flight.bounces > f.bounces then
		f.bounces = f.flight.bounces
		-- As loud as it lands hard, with a bit of dust from the ground.
		local hard = math.clamp(before / 45, 0, 1)
		if hard > 0.06 then
			Sfx.at(HandSounds.bounce, f.flight.position, 0.12 + 0.75 * hard, 30 + 110 * hard)
		end
		if hard > 0.3 then
			local at = f.flight.position
			Pool.play("cloth", CFrame.lookAt(at, at + Vector3.yAxis, Vector3.xAxis), hard)
		end
	end
	local share = if f.flight.resting then 0 else math.clamp(f.flight.velocity.Magnitude / 40, 0.05, 1)
	local spin = TUMBLE * dt * share
	f.turn *= CFrame.Angles(spin.X, spin.Y, spin.Z)
	f.view:place(CFrame.new(f.flight.position) * f.turn * CFrame.new(0, -f.kind.middle, 0))
end

local function showLabel(id: string?, count: number)
	local kind = id and Kinds.get(id)
	label = if kind then `{kind.name}, {count}` else "No grenades"
	labelUntil = os.clock() + LABEL_TIME
end

-- What was just picked, for a moment; fade is 0 to 1.
function Grenades.label(): { text: string, fade: number }
	return { text = label, fade = math.clamp((os.clock() - labelUntil) / 0.4 + 1, 0, 1) }
end

function Grenades.start()
	local player = Players.LocalPlayer
	local gui = Own.screen("Grenades", -1)
	Ears.start()
	Bangs.start(gui)
	Glows.start()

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
			view = ItemView.held(kind.id, nil, HandPose.LARGER),
			pulledAt = os.clock(),
			thrownAt = nil,
			toss = false,
			sent = false,
			pinOut = false,
		}
		arms:start()
		GunController.stow("grenade", true)
	end)
	Net.event("GrenadeFly").OnClientEvent
		:Connect(function(number: number, id: string, position: Vector3, velocity: Vector3)
			local kind = Kinds.get(id)
			if kind == nil then
				return
			end
			local view = ItemView.world(id)
			for _, piece in { "Item_Clip", "Item_Ring", "Item_Lever", "Item_Cap" } do
				view:hide(piece)
			end
			if kind.light then
				view:shine("Item_Tube", kind.light.colour)
				Sfx.at(HandSounds.swing_light, position, 0.4, 80)
			else
				Sfx.at(HandSounds.lever, position, 0.5, 80)
			end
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
			if kind and kind.light then
				local lies = Glows.lies(kind, position, live.turn)
				live.view:place(lies)
				Glows.rests(position, lies)
				task.delay(kind.light.seconds + SPENT, function()
					live.view:destroy()
				end)
				task.delay(kind.light.seconds, function()
					live.view:shine("Item_Tube", SPENT_TUBE)
				end)
			elseif kind and kind.kind == "smoke" then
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
		local now, camera = os.clock(), workspace.CurrentCamera
		if camera and hand then
			stepHand(hand, now, camera, dt)
		elseif camera then
			arms:rest(camera, dt)
		end
		for _, f in flying do
			stepFlying(f, dt)
		end
	end)
end

return Grenades
