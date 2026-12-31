--!strict
-- The server only tells about things to find nearby, so a cheat can't show
-- where everything lies. This keeps a part for each, as server/Loot has them,
-- with the thing itself on it (client/Lying), as long as it is near enough to
-- tell what it is.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Net = require(ReplicatedStorage.Shared.Net)
local Sizes = require(ReplicatedStorage.Shared.View.Sizes)
local Containers = require("./Containers")
local Lying = require("./Lying")

local LootNear = {}

local FAR = 100 -- studs at which something one stud long is drawn, as far as the server tells
local LEAST = 35 -- and the smallest thing
local MORE = 1.15 -- goes again a little later than it came
local EVERY = 0.4

type Thing = {
	item: string,
	at: CFrame,
	look: string?,
	laid: boolean?,
	turned: boolean?,
	box: Model?,
	from: CFrame?,
}

function LootNear.start()
	local folder = Instance.new("Folder")
	folder.Name = "Loot"
	folder.Parent = workspace
	local parts: { [string]: Part } = {}
	local lying: { [string]: { thing: Thing, far: number, drawn: boolean } } = {}
	local function draw(uid: string, eye: Vector3)
		local one, part = lying[uid], parts[uid]
		local away = (part.Position - eye).Magnitude
		if not one.drawn and away < one.far then
			one.drawn = true
			Lying.put(part, one.thing.item, one.thing.look, one.thing)
			one.thing.from = nil -- it falls only once
		elseif one.drawn and away > one.far * MORE then
			one.drawn = false
			part:ClearAllChildren()
		end
	end
	local waited = 0
	RunService.Heartbeat:Connect(function(dt)
		waited += dt
		if waited >= EVERY then
			waited = 0
			local eye = workspace.CurrentCamera.CFrame.Position
			for uid in lying do
				draw(uid, eye)
			end
		end
	end)
	Net.event("LootNear").OnClientEvent:Connect(function(near: { [string]: Thing }, gone: { string })
		for _, uid in gone do
			if parts[uid] then
				parts[uid]:Destroy()
				parts[uid] = nil
				lying[uid] = nil
			end
		end
		for uid, thing in near do
			if parts[uid] then
				parts[uid]:Destroy()
			end
			local part = Instance.new("Part")
			part.Name = thing.item
			part.Size = Vector3.new(1, 0.4, 1)
			part.CFrame = thing.at
			part.Anchored = true
			part.CanCollide = false
			part.CanTouch = false
			part.CanQuery = false
			part.Transparency = 1
			part:SetAttribute("Root", uid)
			part:SetAttribute("Item", thing.item)
			part:AddTag("Loot")
			part.Parent = folder
			parts[uid] = part
			if thing.box then
				Containers.link(part, thing.box)
			end
			local size = Sizes[thing.item]
			local far = if size then math.clamp(size[1] * FAR, LEAST, FAR) else FAR
			lying[uid] = { thing = thing, far = far, drawn = false }
			draw(uid, workspace.CurrentCamera.CFrame.Position)
		end
	end)
end

return LootNear
