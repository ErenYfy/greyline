--!strict
-- The player's own health on their screen, and the keys to treat it. Menus use
-- `use` for a chosen item and zone.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Body = require(ReplicatedStorage.Shared.Health.Body)
local Figure = require("@self/Figure")
local GunController = require("./GunController")
local Input = require("./Input")
local Items = require(ReplicatedStorage.Shared.Items)
local Net = require(ReplicatedStorage.Shared.Net)
local Screen = require("@self/Screen")
local Treating = require("@self/Treating")

local Health = {}

local body: Body.Body? = nil
local using = false
local listeners: { (body: Body.Body) -> () } = {}

function Health.body(): Body.Body?
	return body
end

function Health.onChange(listener: (body: Body.Body) -> ())
	table.insert(listeners, listener)
end

-- Uses a carried item. No id picks what's needed most, no zone the worst one.
function Health.use(uid: string?, zone: Items.Zone?)
	local _, gun = GunController.current()
	if using or (gun and gun.reload) then
		return
	end
	Net.event("HealthUse"):FireServer(uid, zone)
end

function Health.cancel()
	if using then
		Net.event("HealthCancel"):FireServer()
	end
end

function Health.start()
	local player = Players.LocalPlayer
	local gui = Instance.new("ScreenGui")
	gui.Name = "Health"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = -1 -- behind the menus
	gui.Parent = player:WaitForChild("PlayerGui")
	Screen.start(gui)
	Treating.start()
	local figure = Figure.new(gui)

	Net.event("HealthState").OnClientEvent:Connect(function(new: Body.Body, hit: number?)
		if body == nil or (body.dead and not new.dead) then
			Screen.reset()
		end
		body = new
		Screen.show(new, hit)
		if new.dead then
			figure:hide()
		else
			figure:show(new)
		end
		for _, listener in listeners do
			task.spawn(listener, new)
		end
	end)
	Net.event("HealthUse").OnClientEvent:Connect(function(id: string?, seconds: number?)
		using = id ~= nil
		if id then
			Treating.begin(id)
		else
			Treating.stop()
		end
		local def = id and Items.get(id)
		Screen.using(if def then def.name else nil, seconds)
	end)
	Net.event("HealthDied").OnClientEvent:Connect(Screen.died)

	Input.onPressed("heal", function()
		if using then
			Health.cancel()
		else
			Health.use()
		end
	end)
	-- Reaching for the gun lets go of the bandage.
	for _, action in { "fire", "reload" } :: { Input.Action } do
		Input.onPressed(action, Health.cancel)
	end
end

return Health
