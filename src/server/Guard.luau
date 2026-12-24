--!strict
-- Keeps an eye on cheating. Other systems refuse or undo what can't be, and
-- tell it here; here it's scored and written down (Shared/Suspicion).
--
-- Only what no connection and no bug of ours can cause gets someone kicked:
-- messages only the server sends, and floods. Nobody is ever banned by itself.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage.Shared.Net)
local RateLimiter = require(ReplicatedStorage.Shared.Core.RateLimiter)
local Saves = require("./Saves")
local Suspicion = require(ReplicatedStorage.Shared.Suspicion)

local Guard = {}

-- Honest players send about 40 a second at most. After ten seconds without a
-- connection it all comes at once.
local PER_SECOND, BURST = 80, 800
local FLOOD = 2000 -- more than that on top within a minute
local LONGEST = 200 -- letters; nothing we send is longer
local DEEP, WIDE = 4, 100 -- tables in tables, and things in one (a sale has up to 60)
local BIGGEST = 2 ^ 53 -- the ids of players have ten digits and more
local REPEAT = 1 -- seconds between two notes of the same kind

local limit = RateLimiter.new(PER_SECOND, BURST)
local over = RateLimiter.new(FLOOD / 60, FLOOD)
local noted: { [Player]: { [string]: number } } = {}
local gone: { [Player]: boolean } = {}

-- Something odd about this player. `share`: see Suspicion.add.
function Guard.note(player: Player, kind: Suspicion.Kind, detail: string?, share: number?)
	local data, now = Saves.data(player), os.clock()
	local last = noted[player] or {}
	noted[player] = last
	if data == nil or now - (last[kind] or -math.huge) < REPEAT then
		return
	end
	last[kind] = now
	local level = Suspicion.add(data.watch, kind, os.time(), share or 1, detail)
	if level then
		print(`[Guard] {player.UserId} reached {level}: {table.concat(data.watch.notes, " | ")}`)
	end
end

local function kick(player: Player, kind: Suspicion.Kind, detail: string)
	if not gone[player] then
		gone[player] = true
		Guard.note(player, kind, detail)
		player:Kick("You were removed from the game.")
	end
end

-- Whether a value could have come from our own client.
local function sane(value: unknown, depth: number): boolean
	local kind = typeof(value)
	if kind == "number" then
		return math.abs(value :: number) <= BIGGEST -- also false for NaN
	elseif kind == "string" then
		return #(value :: string) <= LONGEST
	elseif kind == "Vector3" then
		return (value :: Vector3).Magnitude < 1e6
	elseif kind == "table" then
		local count = 0
		for key, inner in value :: { [unknown]: unknown } do
			count += 1
			if count > WIDE or depth >= DEEP or not sane(key, depth + 1) or not sane(inner, depth + 1) then
				return false
			end
		end
	end
	return true
end

function Guard.start()
	for _, name in Net.names do
		if Net.fromClient[name] then
			Net.event(name).OnServerEvent:Connect(function(player: Player, ...: unknown)
				local now = os.clock()
				if not limit:allow(player, now) then
					if not over:allow(player, now) then
						kick(player, "flood", name)
					end
					return
				end
				for i = 1, select("#", ...) do
					if not sane((select(i, ...)), 1) then
						Guard.note(player, "junk", name)
						return
					end
				end
			end)
		else
			Net.event(name).OnServerEvent:Connect(function(player: Player)
				kick(player, "forged", name)
			end)
		end
	end
	Players.PlayerRemoving:Connect(function(player)
		noted[player], gone[player] = nil, nil
		limit:forget(player)
		over:forget(player)
	end)
end

return Guard
