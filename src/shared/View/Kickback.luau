--!strict
-- How a shot is felt: the gun slams into the shoulder within a frame or two,
-- rattles, and comes forward again a little too far. The view climbs, is
-- knocked for a moment, and finds most of the way back once the shooting stops.
-- Client only; the game and the preview films go by the same steps.
local Recoil = require("./Recoil")
local Spring = require("../Core/Spring")
local Types = require("../Guns/Types")

export type Kickback = {
	back: Spring.Spring<number>, -- where the hands bring the gun back from
	turn: Spring.Spring<Vector3>,
	shownBack: number, -- the gun itself, a frame or two behind
	shownTurn: Vector3,
	rattle: Spring.Spring<Vector3>, -- metal shaking, too quick to follow
	view: Spring.Spring<Vector3>, -- the head: pitch, yaw, roll
	shownView: Vector3,
	punch: Spring.Spring<number>, -- the view draws in for a moment
	owed: Vector3, -- climb and side still to come: pitch, yaw
	home: Spring.Spring<Vector3>, -- how far the view is from where it was aimed
	quiet: number, -- seconds since the last shot
	hit: number, -- how quickly a blow arrives, per second
	shots: number,
	shaking: number, -- how hard its action shakes the gun
}

export type Step = {
	gun: CFrame, -- around the shoulder
	look: Vector3, -- radians to add to the view this frame: pitch, yaw
	roll: number, -- of the view, all of it
	zoom: number, -- share of the field of view
}

local Kickback = {}

local HIT = 95 -- how quickly a blow arrives, per second: mostly within one frame
local BACK, TURN, VIEW, HOME = 21, 20, 27, 11 -- how quickly each finds back, for the usual rifle
local CLIMB = 60 -- the same for the view
local REST = 0.11 -- seconds without a shot until the view finds back
local HEAD = 0.55 -- of a shot's climb, that the head is thrown about on top
local ROLL = 0.32 -- of the gun's roll, that the head takes
local PUNCH = 0.13 -- how much the view draws in for a stud of kick

function Kickback.new(): Kickback
	return {
		back = Spring.new(0, BACK, 0.6),
		turn = Spring.new(Vector3.zero, TURN, 0.6),
		shownBack = 0,
		shownTurn = Vector3.zero,
		rattle = Spring.new(Vector3.zero, 92, 0.2),
		view = Spring.new(Vector3.zero, VIEW, 0.55),
		shownView = Vector3.zero,
		punch = Spring.new(0, 24, 0.8),
		owed = Vector3.zero,
		home = Spring.new(Vector3.zero, HOME, 1),
		quiet = 10,
		hit = HIT,
		shots = 0,
		shaking = 1,
	}
end

-- Another gun in the hands. A heavy one is shoved rather than snapped, and takes
-- longer to come back.
function Kickback.hold(self: Kickback, recoil: Types.Recoil)
	self.back.speed, self.turn.speed = BACK * recoil.pace, TURN * recoil.pace
	self.view.speed, self.home.speed = VIEW * recoil.pace, HOME * recoil.home
	self.hit = HIT * math.min(1, recoil.pace)
	self.shaking = recoil.rattle
end

-- `left` is the share of it that isn't taken up by something the gun lies on,
-- `settle` the share of the climb that comes back by itself.
function Kickback.shot(self: Kickback, kick: Recoil.Kick, left: number, settle: number)
	self.quiet = 0
	self.shots += 1
	self.back.position += kick.back * left
	self.turn.position += Vector3.new(kick.tilt, kick.yaw, kick.roll) * left
	local other = if self.shots % 2 == 0 then 1 else -1
	self.rattle:push(Vector3.new(-0.6, other, -other * 1.4) * kick.tilt * left * 26 * self.shaking)
	local climb = Vector3.new(kick.climb, kick.side, 0) * left
	self.owed += climb
	self.home.position += climb * settle
	self.home.velocity = Vector3.zero
	self.view.position += Vector3.new(kick.climb * HEAD, -kick.side * HEAD, kick.roll * ROLL) * left
	self.punch.position += kick.back * left * PUNCH
end

-- A knock on the gun that isn't a shot: a magazine going in, the butt meeting
-- the shoulder, a bullet hitting its owner. Radians a second.
function Kickback.knock(self: Kickback, turn: Vector3, back: number?)
	self.turn:push(turn)
	self.back:push(back or 0)
end

-- What the player does against the climb themselves doesn't come back on top.
local function eased(home: number, moved: number): number
	if home * moved >= 0 then
		return home
	end
	return if math.abs(moved) >= math.abs(home) then 0 else home + moved
end

-- `moved` is how far the player turned the view since the last frame: pitch, yaw.
function Kickback.step(self: Kickback, dt: number, moved: Vector3?): Step
	self.quiet += dt
	local hit = 1 - math.exp(-dt * self.hit)
	local back, turn = self.back.position, self.turn.position
	self.shownBack += (back - self.shownBack) * hit
	self.shownTurn += (turn - self.shownTurn) * hit
	self.back:step(dt)
	self.turn:step(dt)
	local rattle = self.rattle:step(dt)
	local all = self.shownTurn + rattle

	local now = self.owed * (1 - math.exp(-dt * CLIMB))
	self.owed -= now
	local home = self.home
	if moved then
		local at = home.position
		home.position = Vector3.new(eased(at.X, moved.X), eased(at.Y, moved.Y), 0)
	end
	if self.quiet > REST then
		local before = home.position
		now += home:step(dt) - before
	end
	local seen = self.shownView + (self.view.position - self.shownView) * hit
	self.view:step(dt)
	now += (seen - self.shownView) * Vector3.new(1, 1, 0)
	self.shownView = seen
	return {
		gun = CFrame.new(0, 0, self.shownBack) * CFrame.Angles(all.X, all.Y, all.Z),
		look = now,
		roll = seen.Z,
		zoom = 1 - self.punch:step(dt),
	}
end

return Kickback
