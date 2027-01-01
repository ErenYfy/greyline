--!strict
-- What Lighting is while a place of the menus or the hideout is shown, and how it was
-- before. The weather on the server goes on, so it has to be said in every frame.
-- Only one place has the light at a time: whoever comes takes it over, and what one
-- of them made of it is never taken for the light of the rest of the game.
local Lighting = game:GetService("Lighting")

local Air = {}
Air.__index = Air

export type Air = typeof(setmetatable(
	{} :: {
		wants: { [string]: any }, -- may change
	},
	Air
))

local before: { [string]: any } = {} -- of the rest of the game
local ours: { [string]: any } = {} -- what it was made
local said: { [string]: any } = {} -- of the wants
local owner: Air? = nil

function Air.new(wants: { [string]: any }): Air
	return setmetatable({ wants = wants }, Air)
end

local function value(number: any): any
	return if type(number) == "table" then Color3.fromRGB(number[1], number[2], number[3]) else number
end

-- What the server has said since the last frame stays: a night that comes in the
-- moment the menu closes would be day for the whole raid.
local function back(name: string)
	if (Lighting :: any)[name] == ours[name] then
		(Lighting :: any)[name] = before[name]
	end
	before[name], ours[name], said[name] = nil, nil, nil
end

function Air.put(self: Air)
	owner = self
	for name in table.clone(before) do
		if self.wants[name] == nil then
			back(name)
		end
	end
	for name, number in self.wants do
		local is = (Lighting :: any)[name]
		local changed = is ~= ours[name]
		if changed then
			before[name] = is
		end
		if changed or number ~= said[name] then
			said[name] = number;
			(Lighting :: any)[name] = value(number)
			ours[name] = (Lighting :: any)[name] -- rounded the way Lighting does
		end
	end
end

function Air.away(self: Air)
	if owner ~= self then
		return -- somebody else has the light by now
	end
	owner = nil
	for name in table.clone(before) do
		back(name)
	end
end

return Air
