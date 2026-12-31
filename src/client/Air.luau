--!strict
-- What Lighting is while a place of the menus or the hideout is shown, and how it was
-- before. The weather on the server goes on, so it has to be said in every frame.
local Lighting = game:GetService("Lighting")

local Air = {}
Air.__index = Air

export type Air = typeof(setmetatable(
	{} :: {
		wants: { [string]: any },
		before: { [string]: any }?, -- of the rest of the game
		ours: { [string]: any }, -- what it was made
		said: { [string]: any }, -- of the wants, which may change
	},
	Air
))

function Air.new(wants: { [string]: any }): Air
	return setmetatable({ wants = wants, before = nil, ours = {}, said = {} } :: any, Air)
end

local function value(number: any): any
	return if type(number) == "table" then Color3.fromRGB(number[1], number[2], number[3]) else number
end

function Air.put(self: Air)
	local old = self.before or {}
	for name, number in self.wants do
		local is = (Lighting :: any)[name]
		if is ~= self.ours[name] then
			old[name] = is
		end
		if is ~= self.ours[name] or number ~= self.said[name] then
			self.said[name] = number;
			(Lighting :: any)[name] = value(number)
			self.ours[name] = (Lighting :: any)[name] -- rounded the way Lighting does
		end
	end
	self.before = old
end

-- What the server has said since the last frame stays: a night that comes in the
-- moment the menu closes would be day for the whole raid.
function Air.away(self: Air)
	for name, number in self.before or {} do
		if (Lighting :: any)[name] == self.ours[name] then
			(Lighting :: any)[name] = number
		end
	end
	self.before, self.ours, self.said = nil, {}, {}
end

return Air
