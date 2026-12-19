--!strict
-- Builds the read-only copy of a profile that is sent to its owner.
-- Never send profile.Data itself: the client must not get references to live tables.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Types = require(ReplicatedStorage.Shared.Types)
local ProfileTemplate = require(script.Parent.ProfileTemplate)

export type View = {
	marks: number,
	level: number,
	xp: number,
	stash: Types.GridState,
	secure: Types.GridState,
}

local ProfileView = {}

function ProfileView.build(data: ProfileTemplate.ProfileData): View
	return {
		marks = data.marks,
		level = data.level,
		xp = data.xp,
		stash = table.clone(data.stash) :: any,
		secure = table.clone(data.secure) :: any,
	}
end

return ProfileView
