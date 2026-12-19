--!strict
local GunParts = require("../src/shared/GunParts")
local WeaponArt = require("../src/shared/WeaponArt")
local Weapons = require("../src/shared/Weapons")
local T = require("./TestKit")

local function near(actual: number, expected: number, label: string, tolerance: number?)
	if math.abs(actual - expected) > (tolerance or 1e-9) then
		error(`{label}: expected {expected}, got {actual}`, 2)
	end
end

local GUNS = { "ar556_sentry", "p9_warden", "k45_bramble", "sr308_longrun", "b338_ridge", "m12_harrow" }

-- Each reworked gun's named moving parts (docs/art/batch2-art-requests.md).
local GUN_PARTS: { [string]: { GunParts.Role } } = {
	ar556_sentry = { "Magazine", "ChargingHandle", "Bolt", "BoltCatch", "MagRelease", "Selector", "Trigger" },
	sr308_longrun = { "Magazine", "ChargingHandle", "Bolt", "BoltCatch", "MagRelease", "Selector", "Trigger" },
	p9_warden = { "Slide", "SlideStop", "Magazine", "MagRelease", "Trigger" },
	k45_bramble = { "ChargingHandle", "Bolt", "Magazine", "MagRelease", "Selector", "Trigger" },
	b338_ridge = { "BoltHandle", "Magazine", "Trigger" },
	m12_harrow = { "Pump", "LoadingPort", "Trigger" },
}

return {
	{
		name = "roles match exact mesh names only",
		run = function()
			for _, r in GunParts.ROLES do
				T.eq(GunParts.roleOf(r), r, r)
			end
			for _, name in
				{ "Mag", "magazine", "MagRelease_2", "Magazine_Poly", "MagWell", "TriggerGuard", "Port" }
			do
				T.eq(GunParts.roleOf(name), nil, name)
			end
		end,
	},
	{
		name = "every reworked gun's moving part has a role and a motion",
		run = function()
			for gun, list in GUN_PARTS do
				for _, r in list do
					T.eq(GunParts.roleOf(r), r, `{gun} {r}`)
					if r ~= "Magazine" then
						T.truthy(GunParts.motion(gun, r), `{gun} {r} motion`)
					end
				end
			end
		end,
	},
	{
		name = "action pieces move back along the bore (+Z in handle space)",
		run = function()
			for _, r in { "ChargingHandle", "Bolt", "Slide", "Pump" } :: { GunParts.Role } do
				local m = GunParts.motion("ar556_sentry", r) :: GunParts.Motion
				T.eq(m.kind, "slide", `{r} kind`)
				T.eq(m.axis, "Z", `{r} axis`)
				T.truthy(m.amount > 0, `{r} goes back`)
			end
		end,
	},
	{
		name = "trigger and selector turn about the axis across the gun",
		run = function()
			local trigger = GunParts.motion("ar556_sentry", "Trigger") :: GunParts.Motion
			T.eq(trigger.kind, "turn")
			T.eq(trigger.axis, "X")
			-- A point below the pin (0, -1, 0) turned by a about X lands at
			-- z = -sin(a): the blade's foot swings back (+Z) for a < 0.
			T.truthy(-math.sin(trigger.amount) > 0, "trigger foot goes back")
			T.truthy(math.abs(trigger.amount) < math.rad(15), "a few degrees")
			local selector = GunParts.motion("ar556_sentry", "Selector") :: GunParts.Motion
			T.eq(selector.axis, "X")
			-- The front of the slide stop (0, 0, -1) lifts: y = sin(a) > 0.
			local stop = GunParts.motion("p9_warden", "SlideStop") :: GunParts.Motion
			T.truthy(math.sin(stop.amount) > 0, "slide stop lifts")
			-- The bolt catch rocks about the bore.
			T.eq((GunParts.motion("ar556_sentry", "BoltCatch") :: GunParts.Motion).axis, "Z")
		end,
	},
	{
		name = "mag release presses towards the gun's left; the K-45 paddle turns",
		run = function()
			local button = GunParts.motion("ar556_sentry", "MagRelease") :: GunParts.Motion
			T.eq(button.kind, "slide")
			T.eq(button.axis, "X")
			T.truthy(button.amount < 0, "towards -X (art +Y, the left)")
			local paddle = GunParts.motion("k45_bramble", "MagRelease") :: GunParts.Motion
			T.eq(paddle.kind, "turn")
		end,
	},
	{
		name = "move kinds: BoltHandle cycles as the bolt",
		run = function()
			T.eq(GunParts.moveKind("Slide"), "Slide")
			T.eq(GunParts.moveKind("Bolt"), "Bolt")
			T.eq(GunParts.moveKind("Pump"), "Pump")
			T.eq(GunParts.moveKind("BoltHandle"), "Bolt")
			T.eq(GunParts.moveKind("ChargingHandle"), nil)
			T.eq(GunParts.moveKind("Magazine"), nil)
		end,
	},
	{
		name = "travel per gun, defaults for unknown guns",
		run = function()
			for _, kind in { "handle", "carrier", "slide", "bolt", "pump" } :: { GunParts.TravelKind } do
				near(GunParts.travel("nope", kind), GunParts.DEFAULT_TRAVEL[kind], kind)
				near(GunParts.travel(nil, kind), GunParts.DEFAULT_TRAVEL[kind], kind)
				for _, gun in GUNS do
					local v = GunParts.travel(gun, kind)
					T.truthy(v > 0 and v < 0.5, `{gun} {kind} travel {v}`)
				end
			end
			-- The carrier rides with the handle.
			for _, gun in { "ar556_sentry", "sr308_longrun", "k45_bramble" } do
				near(GunParts.travel(gun, "carrier"), GunParts.travel(gun, "handle"), gun)
			end
			T.truthy(GunParts.travel("sr308_longrun", "handle") > GunParts.travel("ar556_sentry", "handle"))
		end,
	},
	{
		name = "selector positions per fire mode",
		run = function()
			local step = (GunParts.motion("ar556_sentry", "Selector") :: GunParts.Motion).amount
			near(GunParts.selectorTurn("ar556_sentry", "safe"), 0, "safe")
			near(GunParts.selectorTurn("ar556_sentry", "semi"), step, "semi")
			near(GunParts.selectorTurn("ar556_sentry", "auto"), 2 * step, "auto")
			near(GunParts.selectorTurn("ar556_sentry", nil), 0, "none")
			near(GunParts.selectorTurn("b338_ridge", "bolt"), 0, "bolt")
			T.truthy(
				GunParts.selectorTurn("k45_bramble", "auto") ~= GunParts.selectorTurn("ar556_sentry", "auto")
			)
		end,
	},
	{
		name = "timed moves start and end at rest and peak at 1",
		run = function()
			local curves: { { f: (number) -> number, s: number, label: string } } = {
				{ f = GunParts.triggerPull, s = GunParts.TRIGGER_SECONDS, label = "trigger" },
				{ f = GunParts.press, s = GunParts.PRESS_SECONDS, label = "press" },
			}
			for _, c in curves do
				near(c.f(0), 0, `{c.label} start`)
				near(c.f(c.s), 0, `{c.label} end`)
				near(c.f(-1), 0, `{c.label} before`)
				local peak = 0
				for i = 0, 100 do
					local v = c.f(c.s * i / 100)
					T.truthy(v >= 0 and v <= 1, `{c.label} in range`)
					peak = math.max(peak, v)
				end
				near(peak, 1, `{c.label} peak`, 1e-6)
			end
			near(GunParts.selectorBlend(0), 0, "selector start")
			near(GunParts.selectorBlend(GunParts.SELECTOR_SECONDS), 1, "selector end")
			near(GunParts.slam(0), 1, "slam starts back")
			near(GunParts.slam(GunParts.SLAM_SECONDS), 0, "slam home")
			T.truthy(GunParts.slam(GunParts.SLAM_SECONDS / 2) < 1, "slam moving")
		end,
	},
	{
		name = "rig points MagWell and Port become Handle attachments",
		run = function()
			for _, point in GunParts.POINTS do
				T.eq(WeaponArt.ATTACHMENTS[point], point, point)
			end
			local rig = WeaponArt.get("ar556_sentry")
			T.truthy(rig, "AR rig")
			local points = (rig :: WeaponArt.Rig).points
			T.truthy(points.MagWell and points.Port, "AR has the rework points")
			-- Port on the right (Blender -Y), MagWell under the bore, both inside the box.
			T.truthy(points.Port[2] < 0, "port on the right")
			local r = rig :: WeaponArt.Rig
			for _, name in { "MagWell", "Port" } do
				for axis = 1, 3 do
					local v = points[name][axis]
					T.truthy(
						v >= r.bboxMin[axis] - 1e-6 and v <= r.bboxMax[axis] + 1e-6,
						`{name} axis {axis} in box`
					)
				end
			end
			-- Every reworked gun carries both points.
			for _, id in GUNS do
				local own = WeaponArt.get(id) :: WeaponArt.Rig
				T.truthy(own.points.MagWell ~= nil and own.points.Port ~= nil, `{id} MagWell and Port`)
			end
		end,
	},
	{
		name = "rig groups name a real slot of their gun",
		run = function()
			-- Every weapon rig, so new art is covered as soon as its entry lands.
			for _, id in WeaponArt.weaponIds() do
				local rig = WeaponArt.get(id) :: WeaponArt.Rig
				local stats = Weapons.get(id)
				T.truthy(stats ~= nil, `{id} has stats`)
				local names: { [string]: boolean } = {}
				for _, slot in (stats :: Weapons.WeaponStats).slots do
					names[slot.name] = true
				end
				for mesh, path in rig.groups or {} do
					local top = string.split(path, "/")[1]
					local ok = path == "irons" or path == "muzzleDevice" or names[top] == true
					T.truthy(ok, `{id}: {mesh} -> {path} names no slot`)
				end
			end
		end,
	},
}
