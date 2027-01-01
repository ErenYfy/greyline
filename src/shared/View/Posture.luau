--!strict
-- How a soldier stands: every joint and the gun, worked out from the character's
-- attributes. The server poses bodies with it, for hits. Each screen draws the
-- same stance with all the moves in between (View/BodyPose, client/Acts), so
-- nothing of those has to be sent.
local BodyPose = require("./BodyPose")
local CarryPose = require("./CarryPose")
local GunTypes = require("../Guns/Types")
local Movement = require("../Movement")

export type Body = {
	rest: { [string]: CFrame }, -- each joint in the part above it, standing still
	thigh: number,
	shin: number,
	height: number, -- of the root part's middle above the ground
}

export type Pose = {
	joints: { [string]: CFrame }, -- C0 of each joint in JOINTS
	gun: CFrame?, -- in chest space
}

local Posture = {}

-- Joint, and the part that holds it.
Posture.JOINTS = {} :: { [string]: string }
for name, joint in BodyPose.JOINTS do
	Posture.JOINTS[name] = joint[2]
end

-- What a pose is made of. A change of Pitch alone is small.
Posture.READS = {
	"Crouched",
	"CrouchDepth",
	"Prone",
	"Aside",
	"Lean",
	"Low",
	"Reloading",
	"HandsBusy",
	"Idle",
	"Laid",
	"Pitch",
}

-- Measures a body by the attachments where its parts meet: the joints
-- themselves may be bent already. Nil while parts are still missing.
function Posture.measure(character: Model): Body?
	local function place(part: string, joint: string): CFrame?
		local body = character:FindFirstChild(part)
		local at = body and body:FindFirstChild(`{joint}RigAttachment`)
		return if at and at:IsA("Attachment") then at.CFrame else nil
	end
	local rest: { [string]: CFrame } = {}
	for name, joint in BodyPose.JOINTS do
		local at = place(joint[1], name)
		if at == nil then
			return nil
		end
		rest[name] = at
	end
	local thigh = place("RightUpperLeg", "RightHip")
	local shin = place("RightLowerLeg", "RightKnee")
	local root = character:FindFirstChild("HumanoidRootPart")
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not (thigh and shin and humanoid) then
		return nil
	end
	local body: Body = {
		rest = rest,
		thigh = (rest.RightKnee.Position - thigh.Position).Magnitude,
		shin = (rest.RightAnkle.Position - shin.Position).Magnitude,
		height = humanoid.HipHeight + (if root and root:IsA("BasePart") then root.Size.Y / 2 else 1),
	}
	return body
end

local function number(character: Instance, name: string): number
	local value = character:GetAttribute(name)
	return if type(value) == "number" then value else 0
end

-- How far somebody is on the way into a bed, 0 to 1, and where it is from them.
function Posture.bed(character: Instance, at: CFrame): (number, CFrame?)
	local laid, bed = number(character, "Laid"), character:GetAttribute("Bed")
	if laid > 0 and typeof(bed) == "CFrame" then
		return laid, (at:ToObjectSpace(bed :: CFrame))
	end
	return 0, nil
end

local function legs(character: Instance, body: Body, joints: { [string]: CFrame })
	local rest = body.rest
	local root = character:FindFirstChild("HumanoidRootPart")
	local laid, bed =
		Posture.bed(character, if root and root:IsA("BasePart") then root.CFrame else CFrame.identity)
	if bed then
		local hips, left, right, foot = BodyPose.bed(bed, laid, CFrame.new(0, -0.8, 0))
		joints.Root = rest.Root * CFrame.new(0, 1, 0) * hips * CFrame.new(0, -0.2, 0)
		for side, ankle in { Left = left, Right = right } :: { [string]: Vector3 } do
			local own = hips * Vector3.new(if side == "Left" then -0.5 else 0.5, -0.2, 0)
			local thigh, shin = BodyPose.leg(own, ankle, hips.RightVector)
			joints[`{side}Hip`] = rest[`{side}Hip`] * hips.Rotation:Inverse() * thigh
			joints[`{side}Knee`] = rest[`{side}Knee`] * thigh:Inverse() * shin
			joints[`{side}Ankle`] = rest[`{side}Ankle`] * shin:Inverse() * foot
		end
		return
	end
	if character:GetAttribute("Prone") then
		joints.Root = CarryPose.hips(body.height) * rest.Root.Rotation
		for _, side in { "Left", "Right" } do
			local out = math.rad(if side == "Left" then -9 else 9)
			joints[`{side}Hip`] = rest[`{side}Hip`] * CFrame.Angles(0, 0, out)
			joints[`{side}Knee`] = rest[`{side}Knee`]
			joints[`{side}Ankle`] = rest[`{side}Ankle`] * CFrame.Angles(math.rad(-65), 0, 0)
		end
		return
	end
	local idle = character:GetAttribute("Idle")
	if type(idle) == "string" and BodyPose.SEAT.idles[idle] then
		local seat = BodyPose.SEAT
		local hips = Vector3.new(0, -0.8 - seat.down, 0)
		joints.Root = CFrame.new(0, -seat.down, 0) * rest.Root
		for side, way in { Left = -1, Right = 1 } :: { [string]: number } do
			local ankle = seat.ankle * Vector3.new(way, 1, 1)
			local thigh, shin = BodyPose.leg(hips + Vector3.new(0.5 * way, -0.2, 0), ankle, Vector3.xAxis)
			joints[`{side}Hip`] = rest[`{side}Hip`] * thigh
			joints[`{side}Knee`] = rest[`{side}Knee`] * thigh:Inverse() * shin
			joints[`{side}Ankle`] = rest[`{side}Ankle`] * shin:Inverse()
		end
		return
	end
	local down = -Movement.CROUCH_EYE * Movement.depth(character)
	local hip, knee, ankle = 0, 0, 0
	if down > 0 then
		hip, knee, ankle = CarryPose.crouch(body.thigh, body.shin, down)
	end
	joints.Root = CFrame.new(Movement.ASIDE * number(character, "Aside"), -down, 0) * rest.Root
	for _, side in { "Left", "Right" } do
		joints[`{side}Hip`] = rest[`{side}Hip`] * CFrame.Angles(hip, 0, 0)
		joints[`{side}Knee`] = rest[`{side}Knee`] * CFrame.Angles(knee, 0, 0)
		joints[`{side}Ankle`] = rest[`{side}Ankle`] * CFrame.Angles(ankle, 0, 0)
	end
end

-- Bends an arm to where its hand has to be, from the chest.
local function reach(joints: { [string]: CFrame }, rest: { [string]: CFrame }, side: string, hand: Vector3)
	local upper, lower = BodyPose.arm(side == "Right", hand)
	joints[`{side}Shoulder`] = rest[`{side}Shoulder`] * upper
	joints[`{side}Elbow`] = rest[`{side}Elbow`] * upper:Inverse() * lower
end

-- `rig` is the gun in the hands, nil without one. Parts on a gun change nothing
-- here, so the plain gun will do.
function Posture.solve(character: Instance, body: Body, rig: GunTypes.Rig?): Pose
	local rest = body.rest
	local joints: { [string]: CFrame } = table.clone(rest)
	legs(character, body, joints)
	local pitch = math.rad(number(character, "Pitch"))
	local prone = character:GetAttribute("Prone") == true
	local lean = math.rad(Movement.LEAN) * number(character, "Lean")
	if rig == nil then
		joints.Waist = rest.Waist
			* (if prone then CarryPose.waist(pitch, 0, true) else CFrame.Angles(0, 0, -lean))
		joints.Neck = rest.Neck
			* (if prone then CarryPose.neck(pitch, 0, true) else CFrame.Angles(pitch, 0, 0))
		return { joints = joints }
	end
	local how: "aimed" | "low" | "reload" = "aimed"
	if character:GetAttribute("Reloading") then
		how = "reload"
	elseif character:GetAttribute("Low") or character:GetAttribute("HandsBusy") then
		how = "low"
	end
	local turn = CarryPose.turned(rig, if how == "low" then 0 else 1)
	joints.Waist = rest.Waist * CarryPose.waist(pitch, lean, prone, turn)
	if character:GetAttribute("Idle") == "sleep" then
		joints.Waist = rest.Waist * CFrame.Angles(-BodyPose.SEAT.asleep, 0, 0)
	end
	joints.Neck = rest.Neck * CarryPose.neck(pitch, lean, prone, turn)
	if joints.Root ~= rest.Root and number(character, "Laid") > 0 then
		joints.Waist, joints.Neck = rest.Waist, rest.Neck
	end
	local gun = CarryPose.gun(rig, BodyPose.BODY, pitch, how, prone)
	reach(joints, rest, "Left", gun * CarryPose.support(rig, BodyPose.BODY, gun, how))
	reach(joints, rest, "Right", gun * CarryPose.trigger(rig, how))
	return { joints = joints, gun = gun }
end

return Posture
