--!strict
-- Every moment in which a hand should be holding something, straight from the
-- code the game runs. touch.py measures them against the real models, and
-- tests/holds.spec.luau against what was measured of them (Guns/Grips).
--
-- Call it with { item id: { x, y, z } }, how big the models are.
local harness = require("../../tests/harness")
local ActPose = harness.shared("View/ActPose")
local ArmPose = harness.shared("View/ArmPose")
local CarryPose = harness.shared("View/CarryPose")
local Grenades = harness.shared("Grenades")
local GunParts = harness.shared("View/GunParts")
local GunPose = harness.shared("View/GunPose")
local Guns = harness.shared("Guns")
local HandPose = harness.shared("View/HandPose")
local Items = harness.shared("Items")
local Melee = harness.shared("Melee")
local Reloads = harness.shared("View/Reloads")
local Soldier = harness.shared("Wear/Soldier")
local Using = harness.shared("Health/Using")
local CFrame, Vector3 = harness.CFrame, harness.Vector3

type Sizes = { [string]: { number } }
type Block = { cframe: any, size: any }
type Hand = { side: string, block: Block, on: string? }

local frames: { any } = {}
local sizes: Sizes = {}

local function numbers(cf: any): { number }
	return { cf:GetComponents() }
end

-- `on` in a hand is the one piece it should be holding, or nil for any.
local function add(
	kind: string,
	id: string,
	view: string,
	name: string,
	item: any,
	hands: { Hand },
	more: any?
)
	local list = {}
	for _, hand in hands do
		local size = hand.block.size
		table.insert(list, {
			side = hand.side,
			on = hand.on,
			cframe = numbers(hand.block.cframe),
			size = { size.X, size.Y, size.Z },
		})
	end
	local frame = more or {}
	frame.kind, frame.id, frame.view, frame.name = kind, id, view, name
	frame.item, frame.hands = numbers(item), list
	table.insert(frames, frame)
end

-- The first-person arm: its forearm is the hand.
local function fore(arm: any, hand: any): Block
	return ArmPose.solve(arm.shoulder, hand, arm.pole).fore
end

-- The soldier's arm in chest space, the way IKControl bends it: shoulder, elbow
-- and hand in one plane with the elbow down and out. The block is the lower arm
-- and the hand together.
local at, size = Soldier.STANDING, Soldier.SIZES
local SHOULDER_Y = at.RightUpperArm.Y + 0.391
local UPPER = Vector3.new(0.5, at.RightUpperArm.Y - 0.334 - SHOULDER_Y, 0).Magnitude
local ELBOW = at.RightUpperArm.Y - 0.334
local FORE = ELBOW - at.RightHand.Y -- to the middle of the hand
local TIP = FORE + size.RightHand.Y / 2
local body = {
	leftShoulder = Vector3.new(-1, SHOULDER_Y, 0),
	rightShoulder = Vector3.new(1, SHOULDER_Y, 0),
	arm = UPPER + FORE,
}

local function lower(side: string, hand: any): Block
	local right = side == "right"
	local shoulder = if right then body.rightShoulder else body.leftShoulder
	hand = ActPose.within(shoulder, body.arm, hand)
	local reach = hand - shoulder
	local far = math.max(reach.Magnitude, math.abs(UPPER - FORE) + 0.01)
	local along = (UPPER * UPPER - FORE * FORE + far * far) / (2 * far)
	local pole = Vector3.new(if right then 0.5 else -0.5, -1, 0)
	local bend = (pole - reach.Unit * pole:Dot(reach.Unit)).Unit
	local elbow = shoulder + reach.Unit * along + bend * math.sqrt(math.max(0, UPPER * UPPER - along * along))
	local forward = (hand - elbow).Unit
	local x = forward:Cross(Vector3.new(0, 1, 0.3)).Unit
	return {
		cframe = CFrame.fromMatrix(elbow + forward * (TIP / 2), x, x:Cross(forward).Unit, -forward),
		size = Vector3.new(size.RightHand.X, size.RightHand.Z, TIP),
	}
end

-- Places next to the gun, where a hand touches nothing unless it brings something.
local AIR = { below = true, pouch = true, peek = true, rocked = true, over = true, chamber = true }
local LOADED = { port = true, pushed = true, rod = true, struck = true, wheel = true }

local function gunFrames(gun: any)
	local rig = gun.rig
	local function first(name: string, input: any, on: string?, trigger: string?, only: string?)
		input.aim, input.sprint, input.wall = input.aim or 0, input.sprint or 0, input.wall or 0
		local pose = GunPose.solve(gun, input)
		local parts = {}
		local moved = GunParts.solve(gun, {
			sinceShot = 10,
			boltOpen = false,
			trigger = 0,
			mode = gun.modes[1],
			boltCatch = pose.boltCatch,
			charge = pose.charge,
			lift = pose.lift,
			open = pose.open,
		})
		for part, cf in moved do
			parts[part] = numbers(cf)
		end
		local hands: { Hand } = { { side = "right", block = fore(pose.right, pose.trigger), on = trigger } }
		if only == "left" then
			table.clear(hands)
		end
		if only ~= "right" then
			table.insert(hands, { side = "left", block = fore(pose.left, pose.support), on = on })
		end
		add("gun", gun.id, "first person", name, pose.gun, hands, {
			parts = parts,
			magazine = if pose.magazine
				then numbers(pose.magazine * CFrame.new(-rig.pivots.Magazine))
				else nil,
		})
	end
	local pulled = rig.grips.pulled
	first("idle", {})
	first("aim", { aim = 1 })
	first("sprint", { sprint = 1 })
	first("wall", { wall = 1 })
	local looking = Reloads[gun.reload].check
	first("look at magazine", { check = 1 }, nil, nil, if looking.right then "left" else nil)
	if gun.action == "pump" then
		first("pump", { cycle = 0.44 }, "Pump")
	elseif gun.action == "bolt" then
		first("bolt back", { cycle = 0.49 }, nil, pulled)
	end
	for kind, timeline in Reloads[gun.reload] do
		local done = {}
		local function sample(p: number, hand: "left" | "right", place: string)
			local inHand = p >= timeline.carry[1] and p < timeline.carry[2]
			if done[place] or (not inHand and AIR[place]) then
				return -- an empty hand on its way
			end
			done[place] = true
			local left: string?, right: string? = if inHand then "Magazine" else nil, nil
			if place == "charge" and hand == "right" then
				right = pulled
			elseif place == "charge" or place == "slap" then
				left = pulled
			elseif LOADED[place] and gun.reload == "cylinder" then
				left = "Cylinder"
			end
			-- While one hand works, the other one may be on its way.
			local alone = if timeline.right then hand else nil
			first(`reload {kind}: {place}`, { reload = { kind = kind, progress = p } }, left, right, alone)
		end
		for hand, keys in { left = timeline.hand, right = timeline.right or {} } do
			for i, key in keys do
				local after = keys[i + 1]
				if hand == "right" and key.place == "grip" then
					continue
				end
				sample(key.at, hand, key.place)
				if after and after.place == key.place then
					sample((key.at + after.at) / 2, hand, key.place)
				end
			end
		end
	end

	local function third(name: string, how: string, pitch: number, prone: boolean)
		local frame = CarryPose.gun(rig, body, math.rad(pitch), how, prone)
		add("gun", gun.id, "soldier", name, frame, {
			{ side = "right", block = lower("right", frame * CarryPose.trigger(rig)) },
			{
				side = "left",
				block = lower("left", frame * CarryPose.support(rig, body, frame, how)),
			},
		})
	end
	third("idle", "low", 0, false)
	third("aim", "aimed", 0, false)
	third("aim up", "aimed", 40, false)
	third("aim down", "aimed", -40, false)
	third("aim lying down", "aimed", 0, true)
	third("reload", "reload", 0, false)
	third("reload lying down", "reload", 0, true)
end

local function handsOf(pose: any, left: string?): { Hand }
	local hands: { Hand } = { { side = "right", block = fore(HandPose.RIGHT, pose.right) } }
	if left and pose.left then
		table.insert(hands, {
			side = "left",
			block = fore(HandPose.LEFT, pose.left),
			on = if left ~= "any" then left else nil,
		})
	end
	return hands
end

-- The soldier's chest is turned side on, because the gun is still there.
local look = CFrame.new(0, SHOULDER_Y, 0) * CFrame.Angles(0, math.rad(CarryPose.TURN), 0)

-- Like Client/Acts: the item is put into the palm of the real hand.
local function act(kind: string, id: string, name: string, pose: any, held: any, both: boolean)
	if pose.item == nil then
		return
	end
	local right = lower("right", look * pose.right)
	local left = if pose.left then lower("left", look * pose.left) else nil
	local holds = if pose.bag then left :: Block else right
	local palm = holds.cframe * Vector3.new(0, 0, -holds.size.Z / 2)
	local item = CFrame.new(palm) * look.Rotation * pose.item * CFrame.new(-held)
	local hands: { Hand } = {}
	if not pose.bag or both then
		table.insert(hands, { side = "right", block = right })
	end
	if left and (pose.bag or both) then
		table.insert(hands, { side = "left", block = left })
	end
	add(kind, id, "soldier", name, item, hands)
end

-- Moments after the hands came up in which the item is held, by move.
local MOMENTS = { wrap = { 1, 1.3, 1.6, 1.9 }, swallow = { 1.5, 2.4 }, inject = { 0.7 }, kit = { 1.83 } }

return function(of: Sizes): { any }
	frames, sizes = {}, of
	for _, gun in Guns.list do
		gunFrames(gun)
	end
	for _, grenade in Grenades.list do
		local middle = grenade.middle
		for _, p in { 0.3, 0.55, 0.8, 1 } do
			local pose = HandPose.pull(p, middle)
			local on = if p == 0.55 then "Item_Ring" else nil
			add("grenade", grenade.id, "first person", `pull {p}`, pose.item, handsOf(pose, on))
		end
		for _, toss in { false, true } do
			local name = if toss then "toss" else "throw"
			for _, p in { 0.16, 0.3 } do
				local pose = HandPose.throw(p, middle, toss)
				add("grenade", grenade.id, "first person", `{name} {p}`, pose.item, handsOf(pose))
			end
			local held = Vector3.new(0, middle, 0)
			act("grenade", grenade.id, name, ActPose.throw(ActPose.THROW * 0.3, toss), held, false)
		end
		act("grenade", grenade.id, "pull", ActPose.pull(0.25), Vector3.new(0, middle, 0), false)
	end
	for _, weapon in Melee.list do
		for name, attack in { quick = weapon.quick, heavy = weapon.heavy } do
			for _, p in { 0.2, 0.3, 0.42, 0.55 } do
				local title = `{name} {attack.move} {p}`
				local pose = HandPose.swing(attack.move, p, weapon.points, weapon.twoHands)
				add("melee", weapon.id, "first person", title, pose.item, handsOf(pose, "any"))
				local seen = ActPose.swing(attack.move, p, if weapon.twoHands then 0.55 else nil)
				act("melee", weapon.id, title, seen, weapon.points.grip, weapon.twoHands)
			end
		end
	end
	for _, def in Items.list do
		if def.medical or def.food then
			local use = Using.get(def.id)
			local s = sizes[def.id]
			local box = if s then Vector3.new(s[1], s[2], s[3]) else Vector3.one * 0.3
			for _, now in MOMENTS[use.move] do
				-- The bandage goes round the left arm; only a bag stands on that hand.
				local pose = HandPose.use(use.move, now, box)
				local title = `{use.move} {now}`
				local left = if use.move == "kit" then "any" else nil
				add("medical", def.id, "first person", title, pose.item, handsOf(pose, left))
				local seen = ActPose.use(use.move, now)
				local held = if seen.bag then Vector3.zero else Vector3.new(0, box.Y / 2, 0)
				act("medical", def.id, title, seen, held, seen.bag)
			end
		end
	end
	return frames
end
