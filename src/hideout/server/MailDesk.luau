--!strict
-- Writes to the players in the lobby about what is new for them, and remembers what
-- they have read. What is worth a letter is decided in Shared/Progress/Mail.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Mail = require(ReplicatedStorage.Shared.Progress.Mail)
local MailLayout = require(ReplicatedStorage.Shared.Progress.MailLayout)
local Net = require(ReplicatedStorage.Shared.Net)
local Progress = require(ServerScriptService.Common.Progress)
local RateLimiter = require(ReplicatedStorage.Shared.Core.RateLimiter)
local Saves = require(ServerScriptService.Common.Saves)
local Validate = require(ReplicatedStorage.Shared.Core.Validate)

local MailDesk = {}

local OFTEN = 2 -- seconds: so a trader seems to write, and isn't just a line of the shop

local limit = RateLimiter.new(4, 8)
local known: { [Player]: number } = {} -- the last letter this player was sent

local function send(player: Player, data: Saves.Data)
	known[player] = data.mail.n
	Net.event("Mail"):FireClient(player, data.mail.list, data.mail.read)
end

-- Letters of the traders are news; the others are about something that was said already.
local function tell(player: Player, data: Saves.Data)
	local last = data.mail.list[#data.mail.list]
	local kind = last and last.kind
	if last and (kind == "work" or kind == "shelf" or kind == "hello") then
		Progress.say(player, `{MailLayout.sender(last.from).name} wrote to you`)
	end
end

local function write(player: Player, data: Saves.Data, quiet: boolean?)
	Mail.sync(data.mail, {
		progress = data.progress,
		traders = data.traders,
		parcels = data.parcels,
		now = os.time(),
	})
	if known[player] ~= data.mail.n then
		send(player, data)
		if not quiet then
			tell(player, data)
		end
	end
end

function MailDesk.start()
	Saves.onLoaded(function(player, data)
		write(player, data, true)
	end)
	Net.event("Mail").OnServerEvent:Connect(function(player: Player, from: unknown)
		local data = Saves.data(player)
		if data and Validate.string(from, 40) and limit:allow(player, os.clock()) then
			Mail.read(data.mail, from :: string)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		limit:forget(player)
		known[player] = nil
	end)
	task.spawn(function()
		while true do
			task.wait(OFTEN)
			for _, player in Players:GetPlayers() do
				local data = Saves.data(player)
				if data and known[player] then
					write(player, data)
				end
			end
		end
	end)
end

return MailDesk
