--!strict
-- The first-person arms wear the uniform's own arm meshes.
local harness = require("./harness")
local ArmPose = harness.shared("View/ArmPose")
local Sleeve = harness.shared("View/Sleeve")
local Uniforms = harness.shared("Wear/Uniforms")
local Vector3 = harness.Vector3

-- A left hand out in front, as on a handguard.
local ARM = ArmPose.solve(Vector3.new(-0.7, -0.9, 0), Vector3.new(0, -0.4, -1.9), Vector3.new(-0.5, -1, 0))

-- How far the pieces reach on each side of the block, seen from its middle.
local function reach(block: any, pieces: { any }): (any, any)
	local low, high = Vector3.one * 100, Vector3.one * -100
	for _, piece in pieces do
		for _, x in { -0.5, 0.5 } do
			for _, y in { -0.5, 0.5 } do
				for _, z in { -0.5, 0.5 } do
					local corner = piece.cframe * (piece.size * Vector3.new(x, y, z))
					local at = block.cframe:PointToObjectSpace(corner)
					low, high = low:Min(at), high:Max(at)
				end
			end
		end
	end
	return low, high
end

return {
	["every uniform covers the forearm all the way to the end of the hand"] = function()
		for _, uniform in Uniforms.list do
			for _, side in { "Left", "Right" } do
				local pieces = Sleeve.solve(uniform.id, side, "fore", ARM.fore)
				assert(#pieces >= 2, `{uniform.id} has no {side} sleeve or glove`)
				local low, high = reach(ARM.fore, pieces)
				local half = ARM.fore.size / 2
				for _, axis in { "X", "Y", "Z" } do
					local a, b = (low :: any)[axis] + half[axis], (high :: any)[axis] - half[axis]
					assert(a < 0.01 and a > -0.08, `{uniform.id} {side} {axis}: {a}`)
					assert(b > -0.01 and b < 0.08, `{uniform.id} {side} {axis}: {b}`)
				end
			end
		end
	end,
	["the upper sleeve reaches the elbow, so a straight arm shows no bare block"] = function()
		for _, uniform in Uniforms.list do
			local low = reach(ARM.upper, Sleeve.solve(uniform.id, "Left", "upper", ARM.upper))
			assert(low.Z < 0.001 - ARM.upper.size.Z / 2, `{uniform.id}: {low.Z + ARM.upper.size.Z / 2} short`)
		end
	end,
	["the glove is at the hand's end and the sleeve at the elbow"] = function()
		for _, piece in Sleeve.solve(Uniforms.DEFAULT, "Left", "fore", ARM.fore) do
			local along = ARM.fore.cframe:PointToObjectSpace(piece.cframe.Position).Z
			assert((along < -0.4) == (piece.name == "LeftHand"), `{piece.name} at {along}`)
		end
	end,
	["no uniform means a plain arm"] = function()
		assert(#Sleeve.solve("", "Left", "upper", ARM.upper) == 0)
	end,
}
