--!strict
-- Gear art placement rules (GearArt): attach parts from mesh names, scaling
-- to the body part, side swaps, layering over armor, art ids for worn kit.
local GearArt = require("../src/shared/GearArt")
local Items = require("../src/shared/Items")
local T = require("./TestKit")

local vec = GearArt.vec

local function near(a: number, b: number, label: string)
	if math.abs(a - b) > 1e-9 then
		error(`{label}: expected {b}, got {a}`, 2)
	end
end

local GEAR_CATEGORIES = {
	Helmet = true,
	Armor = true,
	Rig = true,
	Backpack = true,
	Headset = true,
	FaceCover = true,
	Eyewear = true,
	Armband = true,
	Melee = true,
}

return {
	{
		name = "mesh names pick the R15 part they attach to",
		run = function()
			T.eq(GearArt.attachPart("Head_Shell", nil), "Head")
			T.eq(GearArt.attachPart("UpperTorso_Front", nil), "UpperTorso")
			T.eq(GearArt.attachPart("LeftUpperArm_Guard", nil), "LeftUpperArm")
			T.eq(GearArt.attachPart("LowerTorso", nil), "LowerTorso", "bare part name")
			T.eq(GearArt.attachPart("Shell_Head", nil), nil, "prefix must be a part")
			T.eq(GearArt.attachPart("Visor", nil), nil, "no part")
			T.eq(GearArt.attachPart("Visor", "Head"), "Head", "Attach attribute")
			T.eq(GearArt.attachPart("Head_Visor", "UpperTorso"), "UpperTorso", "attribute wins")
			T.eq(GearArt.attachPart("Head_Visor", "Helmet"), "Head", "bad attribute ignored")
		end,
	},
	{
		name = "side swap renames only Left/Right parts",
		run = function()
			T.eq(GearArt.swapSide("LeftUpperArm_Guard"), "RightUpperArm_Guard")
			T.eq(GearArt.swapSide("RightLowerLeg_Pad"), "LeftLowerLeg_Pad")
			T.eq(GearArt.swapSide("UpperTorso_Front"), "UpperTorso_Front")
		end,
	},
	{
		name = "art scales per axis to the body part, uniformly on the head",
		run = function()
			local same = GearArt.scale("UpperTorso", vec(2, 1.6, 1))
			near(same.x, 1, "x")
			near(same.y, 1, "y")
			near(same.z, 1, "z")
			local wide = GearArt.scale("UpperTorso", vec(3, 1.6, 2))
			near(wide.x, 1.5, "wide x")
			near(wide.y, 1, "wide y")
			near(wide.z, 2, "wide z")
			local head = GearArt.scale("Head", vec(1.2, 1.2, 1.2))
			near(head.x, 1, "head")
			local big = GearArt.scale("Head", vec(1.5, 1.8, 1.5))
			near(big.x, 1.5, "big head x")
			near(big.z, 1.5, "big head z (uniform)")
			-- A legacy 2x1x1 head part shows a ~1.2 stud head: no growth.
			local legacy = GearArt.scale("Head", vec(2, 1, 1))
			near(legacy.x, 1, "legacy head")
			local unknown = GearArt.scale("Tail", vec(4, 4, 4))
			near(unknown.y, 1, "unknown part")
		end,
	},
	{
		name = "rigs and packs move out over armor, straps stay",
		run = function()
			T.eq(GearArt.layerShift(nil), 0, "no armor")
			T.eq(GearArt.layerShift(0.05), 0, "thin armor fits under the rig")
			near(GearArt.layerShift(0.3), 0.3 + GearArt.LAYER_GAP - GearArt.RIG_CLEARANCE, "plates")
			T.eq(GearArt.shiftZ(-0.6, 0.2), -0.2, "front goes forward")
			T.eq(GearArt.shiftZ(0.7, 0.2), 0.2, "back goes back")
			T.eq(GearArt.shiftZ(0, 0.2), 0, "middle stays")
		end,
	},
	{
		name = "depth out of the torso box, front or back",
		run = function()
			-- A 0.2 deep plate whose centre is 0.6 in front of a 1 deep torso.
			near(GearArt.depthOut(-0.6, 0.2, 0.5), 0.2, "front plate")
			near(GearArt.depthOut(0.65, 0.3, 0.5), 0.3, "back pack")
			near(GearArt.depthOut(0, 0.8, 0.5), 0, "inside")
		end,
	},
	{
		name = "worn kit looks map to their item's art id",
		run = function()
			T.eq(GearArt.artId("balaclava"), "face_balaclava_bk")
			T.eq(GearArt.artId("headset_comms"), "headset_relay")
			T.eq(GearArt.artId("armband_red"), "armband_red")
			T.eq(GearArt.artId("helmet_hc1"), "helmet_hc1", "item ids pass through")
			T.eq(GearArt.artId("nvg_shroud"), "nvg_shroud", "preset-only look")
			-- Every worn-kit look belongs to one item, so its art is unambiguous.
			local seen: { [string]: string } = {}
			for _, d in Items.all() do
				if d.look ~= nil then
					local look = d.look :: string
					T.eq(seen[look], nil, `look {look} shared by {d.id}`)
					seen[look] = d.id
					T.eq(GearArt.artId(look), d.id, look)
				end
			end
		end,
	},
	{
		name = "the gear brief covers every gear item",
		run = function()
			local fs = require("@lune/fs")
			local brief = fs.readFile("docs/art/gear-art-requests.md")
			local count = 0
			for _, d in Items.all() do
				if GEAR_CATEGORIES[d.category] then
					count += 1
					T.truthy(string.find(brief, `**{d.id}`, 1, true), `{d.id} has a brief entry`)
					local runs = string.match(brief, "## 7%. Runs(.*)$") or ""
					T.truthy(string.find(runs, d.id, 1, true), `{d.id} is in a run`)
				end
			end
			T.eq(count, 154, "gear item count")
		end,
	},
	{
		name = "helmets fit bigger on the head; headsets, other slots and parts untouched",
		run = function()
			local hs, hd = GearArt.headFit("helmet", "Head")
			T.truthy(hs > 1.1 and hs < 1.3, "helmet wider than the head")
			T.truthy(hd > 0, "helmet sits lower")
			-- Headset art is modelled at full size (brief section 9): no extra scale.
			local ss, sd = GearArt.headFit("headset", "Head")
			T.eq(ss, 1, "headset scale")
			T.eq(sd, 0, "headset drop")
			local rs, rd = GearArt.headFit("rig", "UpperTorso")
			T.eq(rs, 1, "rig scale")
			T.eq(rd, 0, "rig drop")
			local ts = GearArt.headFit("helmet", "UpperTorso")
			T.eq(ts, 1, "only head meshes")
		end,
	},
}
