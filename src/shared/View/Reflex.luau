--!strict
-- What a body does without being told to: it jerks where a bullet hits, ducks when
-- one cracks past, hunches when it is hurt, and shifts about when nothing is
-- going on. It bends a pose that View/BodyPose made, with the feet left where
-- they are and the hands kept on the gun. Only looks: the server's own pose, the
-- one that is shot at, knows nothing of it.
local ActPose = require("./ActPose")
local BodyPose = require("./BodyPose")
local Ease = require("../Core/Ease")
local GunTypes = require("../Guns/Types")
local CarryPose = require("./CarryPose")
local Soldier = require("../Wear/Soldier")
local Stance = require("./Stance")

-- A push that springs back by itself. It can't swing over, at any frame rate.
type Spring = { at: Vector3, speed: Vector3 }

export type Wants = {
	speed: number, -- studs a second
	phase: number, -- of the steps, as BodyPose has it
	prone: boolean,
	low: boolean, -- the gun is carried, not aimed
	busy: boolean, -- the hands are loading, treating and so on
	calm: boolean, -- nobody to be afraid of
	hurt: number, -- 0 well to 1 nearly dead
	wound: string?, -- the zone that hurts most
	glance: number, -- radians to the left the head is turned
	idle: string?, -- what it does with itself while it waits (Ai/Idle)
	near: number, -- 1 close by, 0 so far away that small moves can't be seen
	rig: GunTypes.Rig?, -- of the gun in the hands
	wall: number?, -- studs from the middle of the body to a wall on the left
	laid: number?, -- on the way into a bed, 0 to 1
	bed: CFrame?, -- and where that is (BodyPose.bed)
}

type Kept = {
	name: string,
	from: number,
	till: number,
	side: number,
}

export type Reflex = {
	now: number,
	seed: number,
	style: Stance.Stance,
	square: number, -- how far the chest faces ahead
	carry: number, -- how far the gun is where these people carry it
	pushes: { [string]: Spring },
	fold: Spring, -- the chest closes around a hit; X is the turn
	reel: Spring, -- the weight goes after the bullet, and a foot has to catch it
	catch: number, -- which foot: 1 the right one
	start: Spring, -- Y is how much they start at what they just noticed
	wary: boolean,
	duck: Spring, -- Y is how much, X to which side
	hurt: number,
	hold: number, -- the free hand on a wound
	wound: string?,
	shift: number, -- -1 on the left leg to 1 on the right
	turned: number, -- the shoulders come after the head
	quiet: number, -- how much of the calm moves shows
	eased: number, -- how far the gun is down
	stroll: number, -- how much they walk along with nothing to fear
	kept: Kept,
	count: number,
	idles: { [string]: number }, -- how far it is in each of the things it does while waiting
	laid: number,
	bed: CFrame?,
	wall: number,
}

local Reflex = {}

-- What an enemy is up to (its Doing) while nothing is wrong.
-- The last three are the Moles following somebody (Ai/Stalk).
Reflex.CALM = {
	patrol = true,
	follow = true,
	post = true,
	loot = true,
	creep = true,
	still = true,
	lurk = true,
} :: { [string]: boolean }

local QUICK, SLOW, DUCK, START = 17, 9, 8, 9 -- how fast a jerk, a fold, a duck and a start come and go
local REEL = 6
local MOST = 1.25 -- of one push, however many hits come at once
local E = math.exp(1)
local PARTS: { [string]: string } = {
	Head = "head",
	UpperTorso = "chest",
	LowerTorso = "belly",
	LeftUpperArm = "LeftArm",
	LeftLowerArm = "LeftArm",
	LeftHand = "LeftArm",
	RightUpperArm = "RightArm",
	RightLowerArm = "RightArm",
	RightHand = "RightArm",
	LeftUpperLeg = "LeftLeg",
	LeftLowerLeg = "LeftLeg",
	LeftFoot = "LeftLeg",
	RightUpperLeg = "RightLeg",
	RightLowerLeg = "RightLeg",
	RightFoot = "RightLeg",
}

-- Where the left hand goes on a wound, from the middle of the chest. The right
-- one keeps the gun. An arm that was hit isn't lifted.
local PALM = 0.38 -- studs from the middle of a hand to what it lies on
local HOLDS: { [string]: Vector3 } = {
	thorax = Vector3.new(0.02, -0.12, -1.02),
	stomach = Vector3.new(-0.12, -0.78, -1),
	leftLeg = Vector3.new(-0.98, -1.02, -0.5),
	leftArm = Vector3.new(-1.2, -0.95, -0.5),
}

-- Small things people do while they wait, and how long each takes.
local HABITS = {
	{ name = "strap", time = 2.2 },
	{ name = "check", time = 2.8 },
	{ name = "roll", time = 1.6 },
	{ name = "strap", time = 1.6 },
}

-- A hand over the eyes, and one that talks along, from the middle of the chest.
local BROW = Vector3.new(-0.34, 1.52, -0.92)
local SPEAK = Vector3.new(-0.62, 0.02, -1.25)

-- Both hands over a fire, and in a cupboard. The right one; the left is its mirror.
local FIRE = Vector3.new(0.52, -0.12, -1.86)
local SHELF = Vector3.new(0.5, -0.55, -1.75)

-- What needs both hands: the gun hangs from its sling meanwhile.
Reflex.FREE =
	{ warm = true, search = true, sit = true, eat = true, sleep = true, bed = true } :: { [string]: boolean }

-- In a bed: the gun along the body, both hands on it.
local BESIDE = CFrame.fromMatrix(
	Vector3.new(0.3, -0.5, -0.98),
	Vector3.zAxis,
	Vector3.new(0.97, -0.24, 0).Unit,
	Vector3.new(0.24, 0.97, 0).Unit
)
local EYES = Vector3.new(0.12, 1.42, -0.86) -- an arm over the eyes
local BED = 1.1 -- as much of the way into it a second at most

-- Sitting: hands on the knees, or folded on them by somebody who sleeps.
local KNEES = Vector3.new(0.52, -0.62, -1.02)
local FOLDED = { Vector3.new(0.12, -0.78, -1.02), Vector3.new(-0.16, -0.7, -0.96) }

local SIDES: { [string]: number } = { Left = -1, Right = 1 }

local function spring(): Spring
	return { at = Vector3.zero, speed = Vector3.zero }
end

-- `push` is how far it goes at most when nothing else is pushing.
local function kick(s: Spring, push: Vector3, rate: number)
	s.speed += push * rate * E
end

local function settle(s: Spring, rate: number, dt: number)
	local to = s.speed + s.at * rate
	local rest = math.exp(-rate * dt)
	s.at, s.speed = (s.at + to * dt) * rest, (s.speed - to * rate * dt) * rest
end

-- Many hits at once add up to a big one, never to a broken back.
local function kept(s: Spring): Vector3
	local size = s.at.Magnitude
	return if size > 1e-4 then s.at * (MOST * math.tanh(size / MOST) / size) else Vector3.zero
end

local function chance(r: Reflex, what: number): number
	local way = math.sin((r.count + what * 0.37) * 12.9898 + r.seed * 78.233) * 43758.5453
	return way - math.floor(way)
end

-- `stance` is how these people stand (Stance).
function Reflex.new(seed: number, stance: string?): Reflex
	local pushes: { [string]: Spring } = {}
	for _, name in PARTS do
		pushes[name] = pushes[name] or spring()
	end
	return {
		now = 0,
		seed = seed,
		style = Stance.get(stance),
		carry = 0,
		square = 0,
		pushes = pushes,
		fold = spring(),
		reel = spring(),
		catch = 1,
		start = spring(),
		wary = true, -- nobody starts just because they were put there
		duck = spring(),
		hurt = 0,
		hold = 0,
		wound = nil,
		shift = 0,
		turned = 0,
		quiet = 0,
		eased = 1,
		stroll = 0,
		kept = { name = "", from = 0, till = 0, side = 1 },
		count = 0,
		idles = {
			lean = 0,
			wall = 0,
			talk = 0,
			gun = 0,
			road = 0,
			warm = 0,
			search = 0,
			sit = 0,
			eat = 0,
			sleep = 0,
		},
		laid = 0,
		wall = 2,
	}
end

-- The part of a body closest to a point, both seen from the middle of the body.
function Reflex.part(solved: BodyPose.Output, point: Vector3): string
	local nearest, least = "UpperTorso", math.huge
	for name, at in BodyPose.parts(solved) do
		local size = Soldier.SIZES[name]
		if size then
			local inside = at:PointToObjectSpace(point)
			local x = math.max(0, math.abs(inside.X) - size.X / 2)
			local y = math.max(0, math.abs(inside.Y) - size.Y / 2)
			local z = math.max(0, math.abs(inside.Z) - size.Z / 2)
			-- Inside of two at once it's the one whose middle is closer.
			local away = x * x + y * y + z * z + 0.01 * inside:Dot(inside)
			if away < least then
				nearest, least = name, away
			end
		end
	end
	return nearest
end

-- A bullet hit `part` at `point`, going `way`, both seen from the body. The
-- longer `way`, the harder: about 0.5 for a pistol, 1 for a rifle.
function Reflex.hit(r: Reflex, part: string, point: Vector3, way: Vector3)
	local what = PARTS[part]
	local force = math.min(way.Magnitude, 1.6)
	if what == nil or force < 0.01 then
		return
	end
	kick(r.pushes[what], way.Unit * force, QUICK)
	-- Further from the middle it turns the body more.
	local turn = math.clamp(-point.X * way.Unit.Z + point.Z * way.Unit.X, -1, 1) * force
	local flat = Vector3.new(way.X, 0, way.Z)
	local weight = if what == "chest" or what == "belly" then 1 elseif what == "head" then 0.6 else 0.45
	if r.reel.at.Magnitude < 0.15 then
		-- Pushed to one side the foot there catches them, else the one on the side that was hit.
		local to = if math.abs(way.Unit.X) > 0.5 then way.X else point.X
		r.catch = if math.abs(to) > 0.02 then math.sign(to) elseif r.seed % 2 < 1 then 1 else -1
	end
	if flat.Magnitude > 1e-3 then
		kick(r.reel, flat.Unit * force * weight, REEL)
	end
	if what == "head" then
		kick(r.fold, Vector3.new(turn * 0.2, 0.15 * force, 0), SLOW)
	elseif what == "chest" or what == "belly" then
		kick(r.fold, Vector3.new(turn, force, if what == "belly" then force else 0.3 * force), SLOW)
	elseif what == "LeftArm" or what == "RightArm" then
		kick(r.fold, Vector3.new(turn * 0.8, 0.25 * force, 0), SLOW)
	else
		kick(r.fold, Vector3.new(0, 0.45 * force, 0), SLOW)
	end
end

-- A bullet went past on the right (1) or the left (-1).
function Reflex.crack(r: Reflex, side: number)
	-- Under heavy fire they are down already.
	local more = 1 - Ease.clamp01(r.duck.at.Magnitude)
	kick(r.duck, Vector3.new(math.sign(side) * 0.6, 1, 0) * more, DUCK)
end

local function waiting(r: Reflex, still: boolean)
	local k = r.kept
	if r.now < k.till then
		if not still then
			k.till = r.now
		end
		return
	end
	if not still then
		return
	end
	r.count += 1
	local habit = HABITS[1 + math.floor(chance(r, 1) * #HABITS)]
	local does = chance(r, 2) < r.style.restless
	k.name = if does then habit.name else ""
	k.from = r.now + 0.6 + 2.4 * chance(r, 3)
	k.till = k.from + (if does then habit.time * (0.85 + 0.3 * chance(r, 4)) else 1)
	-- Mostly over to the other leg, sometimes on both.
	local onto = chance(r, 5)
	k.side = if onto < 0.2 then 0 elseif k.side > 0 then -0.6 - 0.4 * onto else 0.6 + 0.4 * onto
end

-- Turns the gun around where the right hand holds it, or the left one.
local function around(cf: CFrame, point: Vector3, turn: CFrame): CFrame
	return CFrame.new(point) * turn * CFrame.new(-point) * cf
end

-- The gun and both hands `share` of the way to where these people carry it,
-- around the grip, so it swings in the hand.
local function laying(
	carry: Stance.Carry,
	rig: GunTypes.Rig,
	look: CFrame,
	share: number,
	gun: CFrame,
	right: Vector3,
	left: Vector3
): (CFrame, Vector3, Vector3)
	local to, toRight, toLeft = Stance.place(carry, rig, look)
	local grip = CFrame.new(rig.points.PistolGrip)
	return (gun * grip):Lerp(to * grip, share) * grip:Inverse(),
		right:Lerp(toRight, share),
		left:Lerp(toLeft, share)
end

-- Both hands over the fire: held out, turned over, rubbed together now and then.
-- Or in a cupboard, one after the other, moving things aside.
local function busy(r: Reflex, warm: number, digs: number, right: Vector3, left: Vector3): (Vector3, Vector3)
	local now = r.now + r.seed * 3.1
	local mirror = Vector3.new(-1, 1, 1)
	if warm > 0.001 then
		local cycle = now / 7.5 % 1
		local rubs = Ease.window(cycle, 0.62, 0.7, 0.9, 0.97)
		local float = Vector3.new(0, 0.05 * math.sin(now * 1.7), 0.05 * math.sin(now * 1.1))
		local apart = FIRE + float
		local over = Vector3.new(0.3, 0.1, -1.5)
		local rub = Vector3.new(0, 0.1, 0.13) * math.sin(now * 11)
		right = right:Lerp(apart:Lerp(over + rub, rubs), warm)
		left = left:Lerp(
			(apart * mirror + Vector3.new(0, 0.07 * math.sin(now * 1.3), 0)):Lerp(over * mirror - rub, rubs),
			warm
		)
	end
	if digs > 0.001 then
		local turn = math.sin(now * 2.1)
		local function hand(share: number, more: number): Vector3
			local out = Ease.clamp01(share)
			return Vector3.new(
				0.34 * math.sin(now * 2.6 + more),
				0.42 * math.sin(now * 1.5 + more) + 0.12 * out,
				0.8 * (1 - out)
			)
		end
		right = right:Lerp(SHELF + hand(turn, 0), digs)
		left = left:Lerp(SHELF * mirror + hand(-turn, 2), digs)
	end
	return right, left
end

-- Bends `solved` by what is going on right now. Changes it and gives it back.
function Reflex.step(r: Reflex, wants: Wants, solved: BodyPose.Output, dt: number): BodyPose.Output
	r.now += dt
	local style, small = r.style, Ease.clamp01(wants.near)
	local up = not wants.prone
	for _, push in r.pushes do
		settle(push, QUICK, dt)
	end
	settle(r.fold, SLOW, dt)
	settle(r.duck, DUCK, dt)
	settle(r.reel, REEL, dt)
	settle(r.start, START, dt)
	if wants.calm == r.wary then
		r.wary = not wants.calm
		if r.wary and up then
			kick(r.start, Vector3.new(0, 0.7 + 0.5 * (r.seed * 0.377 % 1), 0), START)
		end
	end
	local function toward(value: number, goal: number, rate: number): number
		return value + (goal - value) * (1 - math.exp(-dt * rate))
	end
	local idle = wants.calm and wants.low and not wants.busy and up
	local still = idle and wants.speed < 0.6
	local sits = wants.calm and up and wants.speed < 0.6
	for what, much in r.idles do
		local seated = BodyPose.SEAT.idles[what] == true
		local on = wants.idle == what and (if seated then sits else still)
		r.idles[what] = toward(much, if on then 1 else 0, if seated then 2.4 else 3.5)
	end
	local asleep = Ease.smooth(r.idles.sleep)
	local seat = Ease.smooth(math.min(1, r.idles.sit + r.idles.eat + r.idles.sleep))
	local lean, talk = Ease.smooth(r.idles.lean) * small, Ease.smooth(r.idles.talk) * small
	local watch = Ease.smooth(r.idles.road) * small
	local props = Ease.smooth(r.idles.wall)
	r.wall = if wants.wall then wants.wall else r.wall
	local warm, digs = Ease.smooth(r.idles.warm) * small, Ease.smooth(r.idles.search) * small
	-- Two who talk take turns: one waves a hand about, the other one nods.
	local turn = math.sin(r.now * 0.9 + r.seed * 6.3)
	local speaks, nods = talk * Ease.clamp01(turn * 3), talk * Ease.clamp01(-turn * 3)
	waiting(r, still and wants.idle == nil)
	r.quiet = toward(r.quiet, if still then 1 else 0, 4)
	r.hurt = toward(r.hurt, Ease.clamp01(wants.hurt), 3)
	r.wound = if wants.wound then wants.wound else r.wound
	local holds = idle and wants.speed < 9 and wants.wound ~= nil and HOLDS[wants.wound] ~= nil
	r.hold = toward(r.hold, if holds then 1 else 0, 5)
	r.shift = toward(r.shift, if still then r.kept.side else 0, 2.2)
	-- Nobody looks a gun over, runs or holds a wound with it on the shoulder.
	local rig, carry = wants.rig, style.carry
	local away = idle
		and wants.speed < 12.5
		and not holds
		and wants.idle ~= "gun"
		and wants.idle ~= "wall"
		and not (wants.idle and Reflex.FREE[wants.idle :: string])
	r.carry = toward(r.carry, if away and carry and rig and Stance.fits(carry, rig) then 1 else 0, 5)
	r.stroll = toward(r.stroll, if idle and wants.speed > 1.5 and wants.speed < 12.5 then 1 else 0, 5)
	r.turned = toward(r.turned, if idle then wants.glance else 0, 1.6)

	local head, chest, belly = kept(r.pushes.head), kept(r.pushes.chest), kept(r.pushes.belly)
	local leftArm, rightArm = kept(r.pushes.LeftArm), kept(r.pushes.RightArm)
	local leftLeg, rightLeg = kept(r.pushes.LeftLeg), kept(r.pushes.RightLeg)
	local fold, duck = kept(r.fold), kept(r.duck)
	-- Whoever walks has a foot in the air already.
	local reel = if up then kept(r.reel) * (1 - 0.6 * Ease.clamp01(wants.speed / 6)) else Vector3.zero
	reel *= math.min(1, 0.9 / math.max(reel.Magnitude, 0.9)) -- never off both feet
	local caught = Ease.clamp01(1 - wants.speed / 2)
	local start = kept(r.start).Y * small
	local quiet = r.quiet * small
	local k = r.kept
	local habit = if quiet > 0.01
		then Ease.window(r.now, k.from, k.from + 0.5, k.till - 0.5, k.till) * quiet
		else 0
	local low = if wants.low and up then 1 else 0
	r.eased = toward(r.eased, low, 9)
	local eased = r.eased
	-- Hand and shoulder go against the legs, a bit after them; the weight comes
	-- down on one foot and then the other. Everybody has their own size of it.
	local stroll = r.stroll * small * (0.8 + 0.4 * (r.seed * 0.618 % 1))
	local steps = wants.phase * 2 * math.pi
	local against, onto = math.cos(steps - 0.4), math.sin(steps)
	local lands = math.cos(steps * 2 - 0.7) -- twice, once for each foot

	-- The hips: down when a leg gives way, over the leg that carries.
	local buckle = leftLeg.Magnitude + rightLeg.Magnitude
	local shift = r.shift * quiet * style.heavy
	local tip = Vector3.zero
	local joints = solved.joints
	local hipsBefore = CFrame.new(0, -1, 0) * joints.Root * CFrame.new(0, 0.2, 0)
	local hips = hipsBefore
	r.laid += math.clamp((wants.laid or 0) - r.laid, -BED * dt, BED * dt)
	r.bed = if r.laid <= 0 then nil else wants.bed or r.bed
	local bed, sits, lies, ankles, soles = r.bed, 0, 0, {} :: { [string]: Vector3 }, CFrame.identity
	if seat > 0.001 then
		-- The crouch the server has them in, undone.
		joints.Waist = joints.Waist:Lerp(CFrame.identity, seat)
	end
	if up then
		tip = (leftLeg + rightLeg) * 0.1 + belly * 0.12 + chest * 0.05
		local roll = 0.16 * (leftLeg.Magnitude - rightLeg.Magnitude) + 0.05 * shift + 0.05 * props
		local down = 0.34 * buckle
			+ 0.3 * duck.Y
			+ 0.1 * fold.Y
			+ 0.2 * start
			+ 0.09 * r.hurt
			+ style.sink * (0.2 + 0.8 * eased)
			+ 0.035 * math.abs(shift)
			+ 0.45 * math.abs(roll)
			+ 0.12 * lean
			+ 0.12 * reel.Magnitude
		local over = Vector3.new(0.13 * shift - 0.08 * duck.X, -down, 0)
			+ Vector3.new(tip.X, 0, tip.Z + 0.5 * lean) * 0.9
			+ reel * 0.27
		hips = CFrame.new(over)
			* CFrame.new(hipsBefore.Position)
			* CFrame.Angles(tip.Z, 0, roll - tip.X)
			* hipsBefore.Rotation
		if seat > 0.001 then
			local low = CFrame.new(0, -0.8 - BodyPose.SEAT.down, 0)
			hips = hips:Lerp(low, seat)
		end
		if bed then
			hips, ankles.Left, ankles.Right, soles, sits, lies = BodyPose.bed(bed, r.laid, hips)
			joints.Waist = joints.Waist:Lerp(CFrame.identity, sits)
			-- One knee is up a bit, and the feet fall apart.
			local knee = if r.seed % 2 < 1 then "Left" else "Right"
			ankles[knee] += bed.UpVector * 0.34 * lies
		end
		for name, side in SIDES do
			local thigh = hipsBefore.Rotation * joints[`{name}Hip`]
			local shin = thigh * joints[`{name}Knee`]
			local foot = shin * joints[`{name}Ankle`]
			local own = Vector3.new(0.5 * side, -0.2, 0)
			local ankle = hipsBefore * own
				+ thigh * Vector3.new(0, -0.822, 0)
				+ shin * Vector3.new(0, -0.926, 0)
			ankle += thigh.RightVector * style.wide * side
			local push = if side == 1 then rightLeg else leftLeg
			if side == 1 then
				ankle += Vector3.new(0, 0.75, 0.75) * lean -- the sole against the wall
			end
			if side == r.catch then
				-- Up on the way out and on the way back.
				local lift = math.min(0.045 * r.reel.speed.Magnitude, 0.22) * Ease.clamp01(reel.Magnitude * 4)
				ankle += (reel * 0.8 + Vector3.new(0, lift, 0)) * caught
			end
			-- A foot off the ground is thrown along; one on it stays.
			local free = Ease.clamp01((ankle.Y + BodyPose.HEIGHT - 0.3) * 4)
			ankle += Vector3.new(push.X, 0, push.Z) * 0.3 * free
			if seat > 0.001 then
				local own = BodyPose.SEAT.ankle * Vector3.new(side, 1, 1)
				-- One foot is always a bit further out.
				own += Vector3.new(0.1 * side, 0, 0.12 * math.sin(r.seed * 5 + side))
				ankle = ankle:Lerp(own, seat)
				foot = foot:Lerp(CFrame.identity, seat)
			end
			local axis = thigh.RightVector
			if bed then
				axis = axis:Lerp(hips.RightVector, sits)
				ankle = ankle:Lerp(ankles[name], sits)
				foot = foot:Lerp(soles * CFrame.Angles(0, -0.3 * side * lies, 0), sits)
			end
			local newThigh, newShin = BodyPose.leg(hips * own, ankle, axis)
			joints[`{name}Hip`] = hips.Rotation:Inverse() * newThigh
			joints[`{name}Knee`] = newThigh:Inverse() * newShin
			joints[`{name}Ankle`] = newShin:Inverse() * foot
		end
		joints.Root = CFrame.new(0, 1, 0) * hips * CFrame.new(0, -0.2, 0)
	end

	-- The back: thrown along with the bullet at first, then closing around it.
	local much = if up then 1 else 0.35
	local breath = 0.012 * math.sin(r.now * 2.6) * r.hurt
	local bent = (
		0.3 * fold.Y
		+ 0.1 * fold.Z
		+ 0.24 * duck.Y
		+ 0.16 * start
		+ 0.05 * buckle
		+ 0.14 * math.min(reel.Magnitude, 0.8)
	)
			* much
		+ (if up then 0.2 * r.hurt + style.slouch * (0.4 + 0.6 * eased) + breath else 0)
	-- Aiming someone keeps the chest up, however they stand.
	bent *= 0.55 + 0.45 * eased
	bent += 0.02 * stroll * lands - 0.2 * lean
	-- Over the fire, and deep into the shelves, further with one hand than the other.
	bent += warm * (0.1 + 0.03 * math.sin(r.now * 0.7 + r.seed))
	bent += seat * (BodyPose.SEAT.awake + 0.015 * math.sin(r.now * 1.6 + r.seed))
	bent += asleep * (BodyPose.SEAT.asleep - BodyPose.SEAT.awake + 0.025 * math.sin(r.now * 1.1 + r.seed))
	bent += digs * (0.16 + 0.06 * math.sin(r.now * 1.3 + r.seed))
	-- And nobody holds a gun up like a statue.
	local alive = (1 - eased) * small * (if up then 1 else 0.3)
	bent += 0.014 * math.sin(r.now * 1.9 + r.seed) * alive
	-- Flat on the back, after bending over on the edge.
	bent *= 1 - lies
	bent += 0.3 * sits * math.sin(math.pi * math.min(1, r.laid / 0.9)) * (1 - lies)
	bent += lies * (0.05 + 0.018 * math.sin(r.now * 1.1 + r.seed))
	local sideways = (0.26 * chest.X + 0.1 * head.X) * much
		+ 0.1 * duck.X
		- 0.05 * shift
		- 0.045 * style.roll * stroll * onto
	local swing = (0.36 * fold.X + r.turned * 0.32 * small) * much
		+ 0.05 * style.roll * stroll * against
		+ 0.016 * math.sin(r.now * 1.13 + r.seed * 2) * alive
		+ 0.17 * math.sin(r.now * 1.05 + r.seed) * digs
	r.square = toward(r.square, if idle then style.square else 0, 4)
	local face = math.rad(CarryPose.TURN) * r.square * (if up then 1 else 0)
	local waist = CFrame.Angles((0.3 * chest.Z + 0.08 * head.Z) * much - bent, swing + face, -sideways)
	joints.Waist = waist * joints.Waist

	-- The head snaps along and the eyes try to stay on what's ahead.
	local tucked = 0.16 * duck.Y + 0.1 * r.hurt * low
	local looks = math.max(if k.name == "check" then habit else 0, Ease.smooth(r.idles.gun) * small)
	local rolls = if k.name == "roll" then habit * math.sin((r.now - k.from) * 4) else 0
	local neck = CFrame.Angles(
		0.42 * head.Z
			- 0.12 * chest.Z
			+ (bent - 0.7 * asleep) * 0.75
			- tucked
			- 0.3 * looks
			- 0.12 * math.abs(rolls)
			- 0.07 * nods * (1 + math.sin(r.now * 7)),
		-r.turned * 0.32 * small * much
			- swing * 0.3
			- face
			+ 0.35 * duck.X * duck.Y
			+ 0.25 * looks
			+ lies * 0.12 * math.sin(r.seed * 7),
		-0.42 * head.X + 0.15 * chest.X + 0.22 * rolls + 0.06 * speaks * math.sin(r.now * 3.1)
	)
	-- The pose itself has the chest turned away from where they look.
	local ahead = solved.look.Rotation
	joints.Neck = ahead * neck * ahead:Inverse() * joints.Neck
	solved.chest = hips * CFrame.new(0, 0.2, 0) * joints.Waist * CFrame.new(0, 0.8, 0)

	-- The arms, seen from the chest.
	local inside = solved.chest.Rotation:Inverse()
	local left, right, gun = solved.left, solved.right, solved.gun
	local function move(by: CFrame, point: Vector3, both: boolean)
		if gun then
			gun = around(gun, point, by)
		end
		right = CFrame.new(point) * by * (right - point)
		if both then
			left = CFrame.new(point) * by * (left - point)
		end
	end
	local free = math.max(warm, digs, seat, sits)
	local carried = gun ~= nil and not wants.busy and free < 0.5
	local lost = leftArm.Magnitude
	if carried then
		-- A carried gun hangs lower when they are tired and higher when they're ready.
		local dip = (0.14 * r.hurt - style.ready) * low
			+ 0.3 * lost
			+ 0.1 * duck.Y * low
			+ 0.2 * fold.Y * (1 - low)
		if math.abs(dip) > 1e-3 then
			move(CFrame.fromAxisAngle((gun :: CFrame).RightVector, -dip), right, true)
		end
		local hit = rightArm.Magnitude
		if hit > 1e-3 then
			-- The butt drops and the gun swings around the hand that still has it.
			local axis = (gun :: CFrame).RightVector
			move(CFrame.fromAxisAngle(axis, 0.42 * hit) * CFrame.Angles(0, -0.3 * hit, 0), left, true)
		end
	end
	local laid = Ease.smooth(r.carry)
	local tied = if carry and carry.left then 1 - laid else 1 -- a hand that hangs free stays where it is
	if gun and rig and carry and laid > 0.001 then
		gun, right, left =
			laying(carry, rig, solved.look * CFrame.Angles(0, -face, 0), laid, gun, right, left)
	end
	if stroll > 0.001 and not wants.busy then
		-- The hand with the gun is heavier and swings less.
		local swung = CFrame.new(BodyPose.BODY.rightShoulder)
			* CFrame.Angles(stroll * (style.give * (against + 0.9) + 0.015 * lands), 0, 0) -- never lower than it hangs
			* CFrame.new(-BodyPose.BODY.rightShoulder)
		right = swung * right
		if gun then
			gun = swung * gun
			if carry == nil or carry.left == nil then
				left = swung * left
			end
		end
		if carry and carry.left then
			-- Further ahead than back, and up a bit at both ends, as an arm does.
			local far = -against * style.swing * stroll * laid * (if against < 0 then 1.15 else 0.75)
			local ahead = math.max(far, 0)
			left += solved.look.Rotation * CFrame.Angles(0, -face, 0) * Vector3.new(
				0.3 * ahead,
				0.3 * far * far + 0.28 * ahead,
				-far
			)
		end
	end
	local dropped = inside * (rightArm * 0.3) - Vector3.new(0, 0.18 * rightArm.Magnitude + 0.06 * fold.Y, 0)
	right += dropped
	if gun then
		gun += dropped
		left += dropped
	end
	left += inside * (leftArm * 0.4) - Vector3.new(0, 0.3 * lost, 0)

	if carried and low == 1 then
		-- One hand is enough for the gun while the other is on the wound.
		local place = r.wound and HOLDS[r.wound]
		local hold = Ease.smooth(r.hold)
		if place and hold > 0.001 then
			move(CFrame.Angles(0, 0, 0.35 * hold), right, false)
			left = left:Lerp(place, hold)
		elseif props > 0.001 then
			-- The palm flat on the wall, as high as the shoulder.
			local level = solved.look * CFrame.Angles(0, -face, 0)
			move(CFrame.Angles(0, 0, 0.2 * props), right, false)
			left = left:Lerp(level * Vector3.new(PALM - r.wall, 0.15, -0.95), props)
		elseif watch > 0.001 then
			left = left:Lerp(BROW, watch)
		elseif speaks > 0.001 then
			local wave = Vector3.new(0.16 * math.sin(r.now * 4.3), 0.2 * math.sin(r.now * 5.7), 0)
			left = left:Lerp(SPEAK + wave, speaks)
		elseif habit > 0 and k.name == "strap" then
			local tug = 0.09 * math.sin((r.now - k.from) * 7) * habit
			left = left:Lerp(Vector3.new(0.12, 0.28 + tug, -1), habit)
		elseif looks * (1 - laid) > 0.001 then
			looks *= 1 - laid
			-- Turns it up to have a look at its side.
			local axis = (gun :: CFrame).LookVector
			move(CFrame.fromAxisAngle(axis, -0.5 * looks), right, true)
			local lift = Vector3.new(0, 0.22, 0) * looks
			gun = CFrame.new(lift) * (gun :: CFrame)
			right, left = right + lift, left + lift
		end
	end

	if seat > 0.001 and not wants.busy then
		-- Now and then the hands go out to the fire.
		local cycle = (r.now + r.seed * 2.3) / 11 % 1
		local out = Ease.window(cycle, 0.5, 0.58, 0.86, 0.95) * (1 - asleep)
		local mirror = Vector3.new(-1, 1, 1)
		right = right:Lerp(KNEES:Lerp(FOLDED[1], asleep), seat)
		left = left:Lerp((KNEES * mirror):Lerp(FOLDED[2], asleep), seat)
		warm = math.max(warm, out * seat)
	end
	if sits > 0.001 and not wants.busy then
		right = right:Lerp(KNEES:Lerp(FOLDED[1], lies), sits)
		left = left:Lerp((KNEES * Vector3.new(-1, 1, 1)):Lerp(FOLDED[2], lies), sits)
		left = left:Lerp(EYES, lies)
		if gun and rig then
			gun = gun:Lerp(BESIDE * CFrame.new(-rig.points.PistolGrip), lies)
			local own = BESIDE * CFrame.new(-rig.points.PistolGrip)
			right = right:Lerp(own * CarryPose.trigger(rig, "low"), lies)
		end
	end
	if math.max(warm, digs, seat) > 0.001 then
		right, left = busy(r, warm, digs, right, left)
	end

	-- Nothing leaves the hands because an arm is too short.
	local slung = Ease.clamp01(free * 2)
	local reach = ActPose.within(BodyPose.BODY.rightShoulder, BodyPose.BODY.arm, right)
	if gun then
		gun = CFrame.new((reach - right) * (1 - slung)) * gun
		left += (reach - right) * tied * (1 - slung)
	end
	right = reach
	left = ActPose.within(BodyPose.BODY.leftShoulder, BodyPose.BODY.arm, left)
	for name, side in SIDES do
		local upper, lower = BodyPose.arm(side == 1, if side == 1 then right else left)
		joints[`{name}Shoulder`], joints[`{name}Elbow`] = upper, upper:Inverse() * lower
	end
	solved.left, solved.right, solved.gun = left, right, gun
	return solved
end

return Reflex
