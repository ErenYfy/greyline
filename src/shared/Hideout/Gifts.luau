--!strict
-- Things picked at random for about a given worth: what the runner brings, and
-- what lies on the hatch in the morning.
local Items = require("../Items")

export type Gift = { id: string, count: number }

local Gifts = {}

local MOST = 3 -- different things in one gift
local LEAST = 0.3 -- a thing is worth at least this share of what is left

-- Everything somebody could carry home under a coat.
local pool: { Items.Def } = {}
for _, def in Items.list do
	local wanted = def.goods or def.medical or def.food or def.grenade or def.melee or def.armor
	if wanted and not def.trophy and def.price > 0 and def.stack == 1 then
		table.insert(pool, def)
	end
end
table.sort(pool, function(a: Items.Def, b: Items.Def)
	return if a.price == b.price then a.id < b.id else a.price < b.price
end)

-- `roll` returns 0 to 1.
function Gifts.draw(worth: number, roll: () -> number): { Gift }
	local gifts: { Gift } = {}
	local left = math.max(worth, pool[1].price)
	for _ = 1, MOST do
		local from, to = nil :: number?, 0
		for i, def in pool do
			if def.price <= left then
				from = if from == nil and def.price >= left * LEAST then i else from
				to = i
			end
		end
		if to == 0 then
			break
		end
		-- Nothing costs that much: the dearest thing, more than once.
		local first = from or to
		local def = pool[math.min(to, first + math.floor(roll() * (to - first + 1)))]
		local count = if from then 1 else math.min(3, left // def.price)
		table.insert(gifts, { id = def.id, count = count })
		left -= def.price * count
	end
	return gifts
end

return Gifts
