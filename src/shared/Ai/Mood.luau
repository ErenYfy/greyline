--!strict
-- How someone's head shows what's on their mind. Nobody in this game talks, so
-- this, and the lamp on a miner's hat, is what warns a player.
local Thoughts = require("./Thoughts")

export type Mood =
	"calm" -- eyes on the road
	| "wary" -- heard something or lost someone: looks left and right
	| "on" -- has seen someone and doesn't take the eyes off them

local Mood = {}

local MOODS: { [string]: Mood } = {
	patrol = "calm",
	follow = "calm",
	post = "calm",
	stare = "on",
	check = "wary",
	listen = "wary",
	search = "wary",
	hold = "wary",
	push = "wary",
	lurk = "wary",
	rise = "wary",
	startled = "wary", -- a friend just dropped
	cover = "wary",
	shoot = "wary",
	shield = "wary",
	screen = "wary",
	overwatch = "wary",
	wait = "wary",
	lamp = "on", -- the Foreman, just before he comes
}

-- Nil for someone who is busy with themselves: running, blind, giving up.
function Mood.of(order: Thoughts.Order): Mood?
	local target = order.target
	if target and target.visible then
		return "on"
	end
	return MOODS[order.state]
end

return Mood
