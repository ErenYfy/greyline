--!strict
-- What Lighting is while a place of the menus is shown (Menu/Set), and how it was
-- before. The weather on the server goes on, so it has to be said in every frame.
local Lighting = game:GetService("Lighting")

local Air = {}
Air.__index = Air

export type Air = typeof(setmetatable(
	{} :: {
		wants: { [string]: any },
		before: { [string]: any }?, -- of the rest of the game
		ours: { [string]: any }, -- what it was made
	},
	Air
))

function Air.new(wants: { [string]: any }): Air
	return setmetatable({ wants = wants, before = nil, ours = {} } :: any, Air)
end

local function value(number: any): any
	return if type(number) == "table" then Color3.fromRGB(number[1], number[2], number[3]) else number
end

function Air.put(self: Air)
	local old = self.before or {}
	for name, number in self.wants do
		local is = (Lighting :: any)[name]
		if is ~= self.ours[name] then
			old[name] = is;
			(Lighting :: any)[name] = value(number)
			self.ours[name] = (Lighting :: any)[name] -- rounded the way Lighting does
		end
	end
	self.before = old
end

function Air.away(self: Air)
	for name, number in self.before or {} do
		(Lighting :: any)[name] = number
	end
	self.before, self.ours = nil, {}
end

return Air
