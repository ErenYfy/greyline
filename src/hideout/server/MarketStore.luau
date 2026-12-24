--!strict
-- Keeps the market's shelves where all servers see them. Everything here
-- yields. Errors come back as nil, they never go further.
local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Market = require(ReplicatedStorage.Shared.Economy.Market)

local MarketStore = {}

local FRESH = 10 -- seconds a shelf is shown again without asking

type Seen = { at: number, shelf: Market.Shelf }

local seen: { [string]: Seen } = {}
local pretend: { [string]: Market.Shelf } = {}
local store: DataStore? = nil

-- A place that was never published has no stores.
local function isPretend(): boolean
	return RunService:IsStudio() and game.PlaceId == 0
end

local function real(): DataStore
	local found = store or DataStoreService:GetDataStore("Market_1")
	store = found
	return found
end

-- For looking only: may be some seconds old, unless it has to be `fresh`.
function MarketStore.read(id: string, fresh: boolean?): Market.Shelf?
	local last = if fresh then nil else seen[id]
	if last and os.clock() - last.at < FRESH then
		return last.shelf
	elseif isPretend() then
		return pretend[id] or {}
	end
	local ok, shelf = pcall(function()
		return real():GetAsync(id)
	end)
	if not ok then
		warn(`[Market] reading {id}: {shelf}`)
		return last and last.shelf
	end
	local found: Market.Shelf = shelf or {}
	seen[id] = { at = os.clock(), shelf = found }
	return found
end

-- Changes a shelf in one step. `change` may run again when another server was
-- quicker, so it must not touch anything else. Returns what `change` returned
-- and true, or nil and false when it didn't happen.
function MarketStore.change<T>(id: string, change: (shelf: Market.Shelf) -> T): (T?, boolean)
	local result: T? = nil
	if isPretend() then
		pretend[id] = pretend[id] or {}
		return change(pretend[id]), true
	end
	local ok, shelf = pcall(function()
		return real():UpdateAsync(id, function(old: Market.Shelf?)
			local new: Market.Shelf = old or {}
			result = change(new)
			return new
		end)
	end)
	if not ok then
		warn(`[Market] changing {id}: {shelf}`)
		seen[id] = nil
		return nil, false
	end
	seen[id] = { at = os.clock(), shelf = shelf :: any }
	return result, true
end

return MarketStore
