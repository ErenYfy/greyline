--!strict
-- Fades what stands between the eye and the target with the sights up. Which parts
-- those are is in shared/View/InTheWay.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GunModel = require(ReplicatedStorage.Shared.GunModel)
local Guns = require(ReplicatedStorage.Shared.Guns)
local InTheWay = require(ReplicatedStorage.Shared.View.InTheWay)
local Scopes = require(ReplicatedStorage.Shared.View.Scopes)

export type SightLine = { step: (self: SightLine, aim: number) -> () }

local SightLine = {}
SightLine.__index = SightLine

-- Nil where the view is free, or is a scope's (client/ScopeView).
function SightLine.new(gun: Guns.Gun, model: GunModel.GunModel): SightLine?
	if gun.sight and Scopes.get(gun.sight, gun.magnified) then
		return nil
	end
	local boxes: { InTheWay.Box } = {}
	for i, part in model.parts do
		table.insert(boxes, { at = model.rest[i], size = part.Size, id = model.names[i] })
	end
	local away = InTheWay.parts(gun, boxes)
	if next(away) == nil then
		return nil
	end
	local parts: { BasePart } = {}
	for i, part in model.parts do
		if away[model.names[i]] then
			table.insert(parts, part)
		end
	end
	return setmetatable({ parts = parts, away = 0 }, SightLine) :: any
end

function SightLine.step(self: any, aim: number)
	local away = Scopes.shown(aim)
	if away == self.away then
		return
	end
	self.away = away
	for _, part in self.parts do
		part.LocalTransparencyModifier = away
	end
end

return SightLine
