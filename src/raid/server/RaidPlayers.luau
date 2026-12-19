--!strict
-- Per-player raid state, owned by the server.

local Players = game:GetService("Players")

export type State = {
	alive: boolean,
	extracted: boolean,
	finished: boolean, -- extracted, killed or MIA: the raid is over for them
	equipped: ("primary" | "primary2" | "holster")?,
	-- The melee weapon is in hand instead of a gun (equipped is nil then).
	meleeDrawn: boolean,
	lastShot: number,
	lastSwing: number, -- os.clock() of the last accepted melee swing
	reloadingUntil: number,
	extractName: string?,
	extractTime: number,
}

local RaidPlayers = {}

local states: { [Player]: State } = {}

function RaidPlayers.add(player: Player): State
	local state: State = {
		alive = false,
		extracted = false,
		finished = false,
		equipped = nil,
		meleeDrawn = false,
		lastShot = 0,
		lastSwing = 0,
		reloadingUntil = 0,
		extractName = nil,
		extractTime = 0,
	}
	states[player] = state
	return state
end

function RaidPlayers.get(player: Player): State?
	return states[player]
end

function RaidPlayers.all(): { [Player]: State }
	return states
end

function RaidPlayers.start()
	Players.PlayerRemoving:Connect(function(player)
		-- Deferred so other PlayerRemoving handlers can still read the state.
		task.defer(function()
			states[player] = nil
		end)
	end)
end

return RaidPlayers
