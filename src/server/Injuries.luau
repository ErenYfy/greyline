--!strict
-- Keeps what a raid did to a player, and gives it back at the start of the next
-- one. The rules, and the switch to turn it off, are in shared/Health/Injuries.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Drifters = require("./Drifters")
local Health = require("./Health")
local Home = require("./Home")
local Quests = require(ReplicatedStorage.Shared.Progress.Quests)
local Rules = require(ReplicatedStorage.Shared.Health.Injuries)
local Saves = require("./Saves")

local Injuries = {}

-- For somebody who goes in as themselves.
function Injuries.begin(player: Player, character: Model)
	local data = Saves.data(player)
	if data then
		local now = Rules.now(data.injuries, os.time(), Home.help(player, "mend"))
		if next(now.parts) or now.energy or now.water then
			Health.setBody(character, Rules.body(now))
		end
	end
end

function Injuries.start()
	Saves.onSettled(function(player, data, _, alive)
		if Drifters.is(player) then
			return -- that was somebody else's body
		end
		local body = if alive and player.Character then Health.body(player.Character) else nil
		if alive and body == nil then
			return
		end
		data.injuries = Rules.after(body, Quests.level(data.progress), os.time())
	end)
end

return Injuries
