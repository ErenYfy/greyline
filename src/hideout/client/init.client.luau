--!strict
-- Starts the lobby's client systems, in the order they depend on each other.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Client = ReplicatedStorage.Client

require(ReplicatedStorage.Shared.Map.Here).follow(workspace)
require(Client.TestNotes).start() -- first, to hear the errors of everything else
require(Client.Speed).start()
require(Client.Input).start()
require(Client.Pointer).start()
require(Client.Settings).start()
require(Client.InventoryClient).start()
require(Client.Habits).start()
require(Client.InventoryScreen).start()
require(Client.QuestScreen).start()
require(Client.TraderScreen).start()
require(Client.ProgressClient).start()
require(Client.UniformScreen).start()
require(Client.CreateScreen).start()
require(Client.HideoutScreen).start()
require(Client.InsuranceScreen).start()
require(Client.GunsmithScreen).start()
require(Client.MarketScreen).start()
require(Client.PlayerScreen).start()
require(Client.Returning).start()
require(Client.LobbyScreen).start()
require(Client.Wear).start()
require(Client.MenuSounds).start()
require(Client.Hums).start()
require(Client.Echo).start()
require(Client.Leaving).start()
require(Client.Arriving).start()
require(Client.TownAhead).start()
