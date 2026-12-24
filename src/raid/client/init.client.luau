--!strict
-- Starts the raid's client systems, in the order they depend on each other.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Client = ReplicatedStorage.Client

require(Client.Input).start()
require(Client.Mover).start()
require(Client.Look).start()
require(Client.Echo).start()
require(Client.Effects).start()
require(Client.GunController).start()
require(Client.InventoryClient).start()
require(Client.GunSwitch).start()
require(Client.Interact).start()
require(Client.InventoryScreen).start()
require(Client.Hud).start()
require(Client.Health).start()
require(Client.ProgressClient).start()
require(Client.RaidHud).start()
require(Client.Grenades).start()
require(Client.Melee).start()
require(Client.Grass).start()
require(Client.HitSounds).start()
require(Client.Acts).start()
require(Client.Wear).start()
require(Client.Footsteps).start()
require(Client.Ambience).start()
require(Client.MenuSounds).start()
