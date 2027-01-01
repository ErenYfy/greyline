--!strict
-- A flare or a light stick from the moment it's lit until it is out. One part
-- with a light for everybody: in the hand, in the air and on the ground, where
-- it is a lamp like the map's own (Ai/Glow, client/Nearby). Client/Grenades/Glows
-- adds the flame.
local Kinds = require(game:GetService("ReplicatedStorage").Shared.Grenades)

export type Lit = {
	kind: Kinds.Grenade,
	part: Part,
	light: PointLight,
	owner: Player?,
	character: Model?,
	from: number, -- when it lights up
	till: number,
	burns: boolean,
}

local Lit = {}

local ABOVE = 0.35 -- studs over the ground, or the ground itself is in its way
local AWAY = CFrame.new(0, -5000, 0)

-- `owner` still has to get it burning; without one it already does.
function Lit.new(kind: Kinds.Grenade, owner: Player?): Lit
	local gives = kind.light :: Kinds.Light
	local part = Instance.new("Part")
	part.Name = "Lit"
	part.Anchored = true
	part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow = false, false, false, false
	part.Transparency = 1
	part.Size = Vector3.one * 0.2
	part.CFrame = AWAY
	local light = Instance.new("PointLight")
	light.Color, light.Range, light.Brightness = gives.colour, gives.range, gives.bright
	light.Shadows = false
	light.Parent = part
	local from = os.clock() + (if owner then Kinds.wait(kind) * gives.lit else 0)
	part:SetAttribute("Kind", kind.id)
	part:SetAttribute("Till", workspace:GetServerTimeNow() + from - os.clock() + gives.seconds)
	part:SetAttribute("Holder", if owner then owner.UserId else nil)
	return {
		kind = kind,
		part = part,
		light = light,
		owner = owner,
		character = nil,
		from = from,
		till = from + gives.seconds,
		burns = false,
	}
end

local function burn(lit: Lit)
	if not lit.burns then
		lit.burns = true
		lit.part.Parent = workspace
		lit.part:AddTag("Lit")
		task.delay(lit.till - os.clock(), function()
			Lit.out(lit)
		end)
	end
end

local function drop(lit: Lit)
	if lit.character then
		lit.character:SetAttribute("HoldsLight", nil)
		lit.character = nil
	end
	lit.part:SetAttribute("Holder", nil)
end

function Lit.out(lit: Lit)
	drop(lit)
	lit.till = 0
	lit.part:Destroy()
end

-- In somebody's hand. False when it has burnt down.
function Lit.carry(lit: Lit, character: Model): boolean
	local now = os.clock()
	if now >= lit.till then
		return false
	elseif now >= lit.from then
		local hand = (
			character:FindFirstChild("RightHand") or character:FindFirstChild("HumanoidRootPart")
		) :: BasePart?
		if hand then
			lit.part.CFrame = CFrame.new(hand.Position + Vector3.new(0, 0.5, 0))
		end
		burn(lit)
		lit.character = character
		character:SetAttribute("HoldsLight", true)
	end
	return true
end

-- In the air.
function Lit.move(lit: Lit, position: Vector3)
	if lit.till > os.clock() then
		drop(lit)
		lit.part.CFrame = CFrame.new(position)
		burn(lit)
	end
end

-- Where it stays.
function Lit.lie(lit: Lit, position: Vector3)
	if lit.till > os.clock() then
		Lit.move(lit, position + Vector3.new(0, ABOVE, 0))
		lit.part:SetAttribute("Lies", position)
		lit.part:AddTag("MapLamp")
	end
end

return Lit
