--!strict
-- Setting up and taking down grenades on wires (server/Tripwires), and the
-- grenade that hangs on each one.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HandSounds = require(ReplicatedStorage.Shared.HandSounds)
local Interact = require("./Interact")
local ItemView = require("./ItemView")
local Items = require(ReplicatedStorage.Shared.Items)
local Net = require(ReplicatedStorage.Shared.Net)
local ProgressClient = require("./ProgressClient")
local Rules = require(ReplicatedStorage.Shared.Grenades.Tripwire)
local Sfx = require("./Sfx")
local Treating = require("./Health/Treating")

local Tripwires = {}

local CONE = math.cos(math.rad(30))

local views: { [BasePart]: ItemView.ItemView } = {}
local busy: { name: string, at: number, takes: number }? = nil

local function lineOf(part: BasePart): Rules.Line
	local half = part.CFrame.LookVector * part.Size.Z / 2
	return { a = part.Position - half, b = part.Position + half }
end

local function add(part: Instance)
	local id = part:GetAttribute("Item")
	if not part:IsA("BasePart") or type(id) ~= "string" then
		return
	end
	local line = lineOf(part)
	local view = ItemView.world(id)
	-- At the end of the wire, upright, with the ring towards it.
	view:place(CFrame.lookAt(line.a:Lerp(line.b, 0.03), line.b) * CFrame.new(0, -0.2, 0))
	views[part] = view
	part:GetAttributeChangedSignal("Pulled"):Once(function()
		Sfx.at(HandSounds.pin, line.a, 1, 60)
	end)
end

local function offer(): Interact.Offer?
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local camera = workspace.CurrentCamera
	if root == nil or camera == nil or busy then
		return nil
	end
	for part in views do
		local at = Rules.nearest(lineOf(part), root.Position)
		local close = (at - root.Position).Magnitude <= Rules.REACH - 0.5
		if close and (at - camera.CFrame.Position).Unit:Dot(camera.CFrame.LookVector) > CONE then
			return {
				text = "[F]  Take the tripwire down",
				use = function()
					Net.event("Tripwire"):FireServer(part)
				end,
			}
		end
	end
	return nil
end

-- What the hands are doing with one, for the bar on the screen.
function Tripwires.using(): { name: string, share: number }?
	local now = busy
	return if now
		then { name = now.name, share = math.clamp((os.clock() - now.at) / now.takes, 0, 1) }
		else nil
end

-- Hangs this grenade on a wire across the way you look.
function Tripwires.set(uid: string)
	Net.event("Tripwire"):FireServer(uid)
end

function Tripwires.start()
	Net.event("Tripwire").OnClientEvent:Connect(function(id: string?, takes: number?, problem: string?)
		if problem then
			ProgressClient.say(problem)
		end
		local def = id and Items.get(id)
		if def and takes then
			busy = { name = `Tripwire, {def.name}`, at = os.clock(), takes = takes }
			Treating.begin(def.id, takes, true)
		elseif busy then
			busy = nil
			Treating.stop()
		end
	end)
	for _, part in CollectionService:GetTagged("Tripwire") do
		add(part)
	end
	CollectionService:GetInstanceAddedSignal("Tripwire"):Connect(add)
	CollectionService:GetInstanceRemovedSignal("Tripwire"):Connect(function(part)
		local view = views[part :: BasePart]
		if view then
			view:destroy()
			views[part :: BasePart] = nil
		end
	end)
	Interact.onOffer(offer)
end

return Tripwires
