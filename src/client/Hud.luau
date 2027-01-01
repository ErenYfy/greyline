--!strict
-- What there is to read about the gun: how full the magazine is, for a moment
-- after looking, and the fire mode when it changes. Never a running count.
-- RaidHud shows it. Also puts away what Roblox itself shows.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Check = require(ReplicatedStorage.Shared.Guns.Check)
local GunController = require("./GunController")
local GunState = require(ReplicatedStorage.Shared.Guns.GunState)
local Own = require("./Own")

local Hud = {}

local MODE_TEXT = { safe = "Safe", semi = "Semi", auto = "Auto" }
local MODE_SHOWN = 1.6 -- seconds

local shown: { main: string, note: string }? = nil

function Hud.gun(): { main: string, note: string }?
	return shown
end

function Hud.start()
	UserInputService.MouseIconEnabled = false
	Own.hideRoblox()
	local lastGun: string?, lastMode, changedAt = nil, 0, -10
	local rested, restedAt = false, -10
	RunService.Heartbeat:Connect(function()
		shown = nil
		local gun, state = GunController.current()
		if gun == nil or state == nil then
			lastGun = nil
			return
		end
		if gun.id ~= lastGun or state.mode ~= lastMode then
			lastGun, lastMode, changedAt = gun.id, state.mode, os.clock()
		end
		if GunController.rested() ~= rested then
			rested, restedAt = not rested, os.clock()
		end
		local fire = MODE_TEXT[GunState.fireMode(gun, state)]
		local jam = state.wear.jammed
		local knows = GunController.knows()
		if knows and jam then
			shown = Check.jam(jam)
		elseif knows == "chamber" then
			shown = {
				main = if state.chambered then "Loaded" else "Empty chamber",
				note = Check.chamber(state.chambered),
			}
		elseif knows then
			local spares = if gun.inside then `{state.loose} rounds` else Check.spares(#state.spares)
			shown = {
				main = Check.magazine(state.mag, gun.magSize),
				note = if knows == "all"
					then `{Check.chamber(state.chambered)}  ·  {spares}  ·  {fire}`
					else `{spares}  ·  {fire}`,
			}
		elseif GunController.lacks() then
			shown = { main = "", note = GunController.lacks() :: string }
		elseif rested and os.clock() - restedAt < MODE_SHOWN then
			shown = { main = "", note = "Gun rested" }
		elseif os.clock() - changedAt < MODE_SHOWN then
			shown = { main = "", note = fire }
		end
	end)
end

return Hud
