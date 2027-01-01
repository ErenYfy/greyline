--!strict
-- Fires on the map: a part tagged `Fire` burns from its middle upwards. Its
-- attribute `Size` is 1 for one in a drum. With `Lit` the map has a lamp there already.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Flicker = require(ReplicatedStorage.Shared.Effects.Flicker)
local Pool = require("./Pool")
local Rules = require(ReplicatedStorage.Shared.Speed)
local Speed = require("../Speed")

type Fire = {
	part: BasePart,
	spot: Pool.Spot,
	above: Attachment,
	light: PointLight,
	size: number,
	seed: number,
	lit: boolean,
	on: boolean,
}

local Fires = {}

local FAR = 450 -- studs
local COLOUR = Color3.fromRGB(255, 150, 72)
local HIGH = Vector3.new(0, 1.2, 0) -- the light comes from the flames, not the coals

local fires: { [Instance]: Fire } = {}

local function add(part: Instance)
	if not part:IsA("BasePart") or fires[part] then
		return
	end
	local size = (part:GetAttribute("Size") :: number?) or 1
	local spot = Pool.spot("fire", part)
	spot.at.WorldCFrame = CFrame.lookAt(part.Position, part.Position + Vector3.yAxis, Vector3.xAxis)
	Pool.dress(spot, size, nil)
	local above = Instance.new("Attachment")
	above.Position = HIGH * size
	above.Parent = part
	local light = Instance.new("PointLight")
	light.Color = COLOUR
	light.Range = math.min(60, 26 * size)
	local lit = part:GetAttribute("Lit") == true
	light.Parent = above
	fires[part] = {
		part = part,
		spot = spot,
		above = above,
		light = light,
		size = size,
		seed = Flicker.seed(part.Position.X, part.Position.Y, part.Position.Z),
		lit = lit,
		on = false,
	}
	part:SetAttribute("Sound", "fire")
	part:AddTag("Hum")
end

function Fires.start()
	CollectionService:GetInstanceAddedSignal("Fire"):Connect(add)
	CollectionService:GetInstanceRemovedSignal("Fire"):Connect(function(part)
		-- The same part may come back when the player does, and gets new flames.
		local fire = fires[part]
		if fire then
			fire.spot.at:Destroy()
			fire.above:Destroy()
			fires[part] = nil
		end
	end)
	for _, part in CollectionService:GetTagged("Fire") do
		add(part)
	end
	RunService.Heartbeat:Connect(function()
		local camera = workspace.CurrentCamera
		if camera == nil then
			return
		end
		local now = workspace:GetServerTimeNow()
		for _, fire in fires do
			local on = (fire.part.Position - camera.CFrame.Position).Magnitude < FAR
			for i, puff in fire.spot.recipe.puffs do
				local emitter = fire.spot.emitters[i]
				if on then
					emitter.Rate = Rules.count(puff.count, Speed.now().puffs, puff.vital)
				end
				emitter.Enabled = on
			end
			fire.light.Enabled = on and not fire.lit
			fire.light.Shadows = Speed.now().shadows > 0
			fire.light.Brightness = 1.7 * Flicker.fire(now, fire.seed)
		end
	end)
end

return Fires
