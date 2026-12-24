--!strict
-- What a bullet has left after going through something. Boards, plaster and
-- sheet metal let it pass, slower than before; stone and thick steel stop it.
-- The server's hits use this, and so do the holes on the screens.
local Pierce = {}

Pierce.DEEP = 2 -- studs; nothing thicker is ever gone through
Pierce.MOST = 5 -- things one bullet goes through at most

local SHEET = 0.7 -- studs; thinner metal on the map stands for sheet, thicker is solid
local SPENT = 0.12 -- share of its speed under which a round just drops

-- What it takes, on the scale of a round's penetration: for each stud of way,
-- or once for something that is thin whatever its size on the map.
type Hold = { stud: number?, once: number? }

local WOOD: Hold = { stud = 22 }
local METAL: Hold = { once = 13 }
local SOFT: Hold = { stud = 7 }

-- By the name of the Roblox material. Anything else stops every bullet.
local BY_MATERIAL: { [string]: Hold } = {
	Wood = WOOD,
	WoodPlanks = WOOD,
	Plaster = { stud = 15 },
	RoofShingles = WOOD,
	Metal = METAL,
	DiamondPlate = METAL,
	CorrodedMetal = METAL,
	Foil = METAL,
	SmoothPlastic = METAL, -- painted steel: lockers, cars, signs
	Plastic = { stud = 12 },
	Cardboard = SOFT,
	Fabric = SOFT,
	Carpet = SOFT,
	Rubber = { stud = 45 },
	Glass = { once = 1.5 },
	Neon = { once = 1.5 }, -- lamps
}

-- The share of its speed a round still has behind `thick` studs of a material,
-- or nil when it stays in there. `penetration` is the round's own, `speed` the
-- share of its muzzle speed it arrives with.
function Pierce.left(material: string, thick: number, penetration: number, speed: number): number?
	local hold = BY_MATERIAL[material]
	if hold == nil or thick > Pierce.DEEP or (hold == METAL and thick > SHEET) then
		return nil
	end
	local power = penetration * speed ^ 2
	local cost = hold.once or (hold.stud or 0) * thick
	if cost >= power then
		return nil
	end
	-- What it takes is energy, and that goes with the square of the speed.
	local share = math.sqrt(1 - cost / power)
	return if speed * share < SPENT then nil else share
end

return Pierce
