--!strict
-- Which pieces of the uniform cover a block of the first-person arm, and where.
-- They are the soldier's own arm meshes, made as slim as the block: the same
-- arm, only with its cloth and glove on.
local ArmPose = require("./ArmPose")
local Shapes = require("../Wear/Shapes")

export type Piece = { name: string, cframe: CFrame, size: Vector3 }

local Sleeve = {}

-- The soldier's arm, from the middle of its body part up and down. The forearm
-- block is his lower arm and hand in one.
local UPPER = { { body = "UpperArm", at = 0 } }
local FORE = { { body = "LowerArm", at = 0 }, { body = "Hand", at = -0.626 } }
local UPPER_ENDS = { 0.585, -0.585 }
local FORE_ENDS = { 0.526, -0.776 }

-- The mesh hangs down with its front to -Z; the block points along -Z. Raised
-- to aim, the front of the arm is on top.
local TURN = CFrame.Angles(math.pi / 2, 0, 0)

function Sleeve.solve(
	uniform: string,
	side: "Left" | "Right",
	which: "upper" | "fore",
	block: ArmPose.Block
): { Piece }
	local shape = Shapes.get(uniform)
	local pieces = {}
	local ends = if which == "upper" then UPPER_ENDS else FORE_ENDS
	local long = block.size.Z / (ends[1] - ends[2])
	local wide = block.size.X
	local middle = (ends[1] + ends[2]) / 2
	for _, part in if which == "upper" then UPPER else FORE do
		for _, mesh in if shape then shape.pieces else {} do
			if mesh.body == side .. part.body then
				local c = mesh.centre
				local at, length = (part.at + c.Y - middle) * long, mesh.size.Y * long
				if which == "upper" and length > block.size.Z / 2 then
					-- Down to the elbow, or a straight arm shows the bare block there.
					local short = math.max(0, at - length / 2 + block.size.Z / 2)
					at, length = at - short / 2, length + short
				end
				local offset = Vector3.new(c.X * wide, at, c.Z * wide)
				table.insert(pieces, {
					name = mesh.name,
					cframe = block.cframe * TURN * CFrame.new(offset),
					size = Vector3.new(mesh.size.X * wide, length, mesh.size.Z * wide),
				})
			end
		end
	end
	return pieces
end

return Sleeve
