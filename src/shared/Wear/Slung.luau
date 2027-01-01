--!strict
-- Where the guns are that somebody carries but doesn't hold: a long one on its
-- sling across the back, over armor and pack, muzzle down; a pistol on the right
-- thigh. Everything is measured from the gun and from what is worn, so any gun
-- hangs on any gear.
local Fit = require("./Fit")
local GunTypes = require("../Guns/Types")
local Soldier = require("./Soldier")

export type Hung = { body: string, at: CFrame } -- the gun's own origin, seen from that part of the body

local Slung = {}

local STEEP, FLAT = math.rad(24), math.rad(62) -- off straight down, across the back
local STOCK, STOCK_MOST = 0.75, 1.15 -- how far the butt is above the middle of the chest; higher and it hides the head
local LONG, OVER = 3.9, 1.1 -- a gun longer than this looks over the shoulder, a stud longer this far
local ASIDE = 0.25 -- the middle of it is at most this far beside the spine, or the barrel would stick out like a pole
local KNEES = -2.4 -- the muzzle stays above this, or it would drag along the ground on the way down
local OUT = 0.03 -- studs of air
local APART = 0.42 -- two of them lie beside each other, not in each other
local BETWEEN = 0.75 -- only what is this close to the spine carries the gun
local THIGH = Vector3.new(0, 0.12, -0.04)

-- How far the back of what they wear is behind the middle of the chest.
function Slung.back(worn: { string }): number
	local far = Soldier.SIZES.UpperTorso.Z / 2
	for _, piece in Fit.solve(worn, {}) do
		if piece.body == "UpperTorso" and math.abs(piece.offset.X) - piece.size.X / 2 < BETWEEN then
			local half = piece.offset.Rotation * (piece.size / 2)
			far = math.max(far, piece.offset.Z + math.abs(half.Z))
		end
	end
	return far
end

-- One place for every gun, in the same order. `guns` are as big as others see them.
function Slung.places(worn: { string }, guns: { GunTypes.Gun }): { Hung }
	local behind = nil :: number?
	local places: { Hung } = {}
	local side = 1
	for _, gun in guns do
		local rig = gun.rig
		local middle = (rig.min + rig.max) / 2
		if gun.hold == "pistol" then
			local wide = (Soldier.SIZES.RightUpperLeg.X + rig.max.X - rig.min.X) / 2 + OUT
			local at = CFrame.new(THIGH + Vector3.new(wide, 0, 0)) * CFrame.Angles(math.rad(-90), 0, 0)
			-- The grip is at the hand, the barrel along the leg.
			table.insert(places, {
				body = "RightUpperLeg",
				at = at
					* CFrame.new(-Vector3.new(middle.X, rig.points.PistolGrip.Y, rig.points.PistolGrip.Z)),
			})
			continue
		end
		local back = behind or Slung.back(worn)
		local thick = rig.max.X - rig.min.X
		-- The longer it is, the flatter it hangs, and then the higher.
		local long = rig.max.Z - rig.min.Z
		local top = STOCK + OVER * math.clamp(long - LONG, 0, 1)
		local tilt = math.clamp(math.acos(math.min(1, (top - KNEES) / long)), STEEP, FLAT)
		local stock = math.clamp(KNEES + long * math.cos(tilt), STOCK, math.max(STOCK_MOST, top))
		-- Lying on its right side: the bolt handle would dig into the back otherwise.
		local muzzle = Vector3.new(-math.sin(tilt) * side, -math.cos(tilt), 0)
		local up = Vector3.new(math.cos(tilt) * side, -math.sin(tilt), 0)
		local turn = CFrame.fromMatrix(Vector3.zero, up:Cross(-muzzle), up, -muzzle)
		local beside = math.max(0.3 * math.sin(tilt) / math.sin(STEEP), long / 2 * math.sin(tilt) - ASIDE)
		local butt = Vector3.new(beside * side, stock, back + OUT + thick / 2)
		table.insert(places, {
			body = "UpperTorso",
			at = CFrame.new(butt) * turn * CFrame.new(-middle.X, -middle.Y, -rig.max.Z),
		})
		behind = back + APART
		side = -side
	end
	return places
end

return Slung
