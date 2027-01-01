--!strict
-- Everything worn on the head, and the parts that go on helmets. Which part
-- goes on which helmet is measured from the models (Wear/Shapes).
local Shapes = require("../Wear/Shapes")
local Types = require("./Types")

local list: { Types.Def } = {}

local function add(
	id: string,
	name: string,
	short: string,
	slot: Types.Slot,
	size: { w: number, h: number },
	weight: number,
	price: number
): Types.Def
	local def: Types.Def = {
		id = id,
		name = name,
		short = short,
		size = size,
		weight = weight,
		price = price,
		stack = 1,
		slots = { slot },
	}
	table.insert(list, def)
	return def
end

local SMALL, WIDE, BIG = { w = 1, h = 1 }, { w = 2, h = 1 }, { w = 2, h = 2 }

-- How much of the head a helmet covers.
local HIGH: { Types.Area } = { "top", "back" }
local LOW: { Types.Area } = { "top", "back", "ears" }
local FULL: { Types.Area } = { "top", "back", "ears", "face", "jaw" }

-- id, name, short, kg, price, class, durability, ricochet, covers
type Helmet = { any }
local helmets: { Helmet } = {
	{ "varrow_hc", "Grey Varrow HC Helmet", "HC GY", 1.2, 52000, 3, 38, 0.3, HIGH },
	{ "varrow_hc_bk", "Black Varrow HC Helmet", "HC BK", 1.2, 52000, 3, 38, 0.3, HIGH },
	{ "varrow_hc_tn", "Tan Varrow HC Helmet", "HC TN", 1.2, 52000, 3, 38, 0.3, HIGH },
	{ "varrow_hc_carbon", "Grey Varrow HC Carbon", "HC-C GY", 0.8, 62000, 3, 36, 0.3, HIGH },
	{ "varrow_mt", "Grey Varrow MT Helmet", "MT GY", 1, 26000, 2, 30, 0.2, HIGH },
	{ "varrow_sf", "Tan Varrow SF Helmet", "SF TN", 1.4, 82000, 4, 44, 0.35, HIGH },
	{ "varrow_sf_rg", "Ranger Green Varrow SF Helmet", "SF RG", 1.4, 82000, 4, 44, 0.35, HIGH },
	{ "varrow_sf_wg", "Wolf Grey Varrow SF Helmet", "SF WG", 1.4, 82000, 4, 44, 0.35, HIGH },
	{ "wrenfold_caiman", "Tan Wrenfold Badger", "Badger TN", 1.1, 58000, 3, 38, 0.3, HIGH },
	{ "wrenfold_caiman_mc", "Veldt Wrenfold Badger", "Badger VD", 1.1, 58000, 3, 38, 0.3, HIGH },
	{ "wrenfold_caiman_wg", "Wolf Grey Wrenfold Badger", "Badger WG", 1.1, 58000, 3, 38, 0.3, HIGH },
	{ "wrenfold_caiman_bump", "Tan Wrenfold Badger Bump", "Badger B TN", 0.6, 11000, 1, 16, 0.1, HIGH },
	{ "bump_tn", "Tan Bump Helmet", "Bump TN", 0.6, 9000, 1, 15, 0.1, HIGH },
	{ "eldmark_lb", "Desert Digital Eldmark LB Shell", "LB DD", 1.4, 47000, 3, 38, 0.3, HIGH },
	{ "eldmark_ridgeback", "Tan Eldmark Ridgeback", "Ridgeback TN", 1.5, 56000, 3, 46, 0.3, HIGH },
	{ "eldmark_lw", "Coyote Eldmark LW Shell", "LW CY", 1.2, 18000, 2, 32, 0.2, LOW },
	{ "eldmark_ac", "Eldmark AC Combat Helmet", "AC", 1.4, 44000, 3, 40, 0.25, LOW },
	{ "calder_cb", "Black Calder CB Helmet", "CB BK", 1.1, 55000, 3, 40, 0.35, HIGH },
	{ "calder_railback", "Coyote Calder Railback", "Railback CY", 1.3, 50000, 3, 40, 0.3, HIGH },
	{ "calder_railback_bk", "Black Calder Railback", "Railback BK", 1.3, 50000, 3, 40, 0.3, HIGH },
	{ "clearholt_warden", "Tan Clearholt Warden", "Warden TN", 1.6, 62000, 3, 42, 0.3, LOW },
	{ "ashby_cs", "Tan Ashby Combat Shell", "Combat TN", 1.5, 46000, 3, 42, 0.25, LOW },
	{ "ashby_cs_bk", "Black Ashby Combat Shell", "Combat BK", 1.5, 46000, 3, 42, 0.25, LOW },
	{ "ashby_cs_od", "Olive Ashby Combat Shell", "Combat OD", 1.5, 46000, 3, 42, 0.25, LOW },
	{ "pasgt", "Woodland K-85 Combat Helmet", "K-85 WL", 1.7, 34000, 3, 38, 0.25, LOW },
	{ "foreman", "Foreman's Hard Hat", "Hard hat", 2.2, 88000, 4, 50, 0.4, LOW },
	{ "miner", "Miner's Hard Hat", "Miner", 0.9, 7000, 1, 18, 0.1, HIGH },
	{ "miner_or", "Orange Miner's Hard Hat", "Miner OR", 0.9, 7000, 1, 18, 0.1, HIGH },
	{ "miner_gn", "Green Miner's Hard Hat", "Miner GN", 0.9, 7000, 1, 18, 0.1, HIGH },
	{ "nightshift", "Night Shift Hard Hat", "Night S", 1.3, 26000, 2, 34, 0.25, HIGH },
	{ "mine4", "Foreman's White Hat", "Mine 4", 1.8, 92000, 4, 50, 0.4, HIGH },
	{ "steelpot", "Kordava Pot Steel Helmet", "Steelpot", 1.5, 14000, 2, 30, 0.25, LOW },
	{ "sphere", "Olive Orb-4 Steel Helmet", "Orb-4 OD", 3.4, 84000, 4, 54, 0.4, LOW },
	{ "kordava_k28", "Olive Kordava K-28", "K-28 OD", 2, 16000, 2, 34, 0.3, LOW },
	{ "kordava_k47", "Olive Kordava K-47", "K-47 OD", 1.4, 50000, 3, 40, 0.3, LOW },
	{ "kordava_k47_bk", "Black Kordava K-47", "K-47 BK", 1.4, 50000, 3, 40, 0.3, LOW },
	{ "kordava_k47_px", "Mossgrid Kordava K-47", "K-47 MG", 1.4, 50000, 3, 40, 0.3, LOW },
	{ "kordava_k63", "Kordava K-63 Assault Helmet", "K-63", 2.9, 96000, 4, 52, 0.4, LOW },
	{ "kordava_lynx", "Black Kordava Lynx", "Lynx BK", 3.2, 104000, 4, 56, 0.45, LOW },
	{ "kordava_lynx_od", "Olive Kordava Lynx", "Lynx OD", 3.2, 104000, 4, 56, 0.45, LOW },
	{ "kordava_z12", "Kordava Z-12 Titanium Helmet", "Z-12", 3.6, 128000, 5, 52, 0.45, LOW },
	{ "kordava_tanker", "Kordava Tank Crew Helmet", "Tanker", 1.3, 9000, 1, 20, 0.1, LOW },
	{ "hc4_shield", "Olive HC-4 Shield Helmet", "HC-4 OD", 2.4, 112000, 4, 46, 0.3, LOW },
	{ "anvil", "Kordava Anvil Assault Helmet", "Anvil", 4.2, 210000, 5, 72, 0.45, LOW },
	{ "halo_visor", "Varrow Halo Mask Helmet", "Halo", 2.1, 74000, 3, 36, 0.25, FULL },
	{ "picket", "Bastel Picket Riot Helmet", "Picket", 1.8, 34000, 2, 34, 0.15, FULL },
}
for _, h in helmets do
	local def = add(`helmet_{h[1]}`, h[2], h[3], "helmet", BIG, h[4], h[5])
	def.trophy = if h[1] == "foreman" or h[1] == "mine4" then true else nil
	def.armor = { class = h[6], durability = h[7], zones = { "head" }, ricochet = h[8], covers = h[9] }
end

add("hat_ballcap", "Ranger Green Ball Cap", "Cap RG", "helmet", WIDE, 0.1, 1800)
add("hat_bandana", "Olive Bandana", "Bandana", "helmet", SMALL, 0.05, 900)
add("hat_beret", "Wool Beret", "Beret", "helmet", SMALL, 0.1, 2200)
add("hat_boonie", "Veldt Boonie Hat", "Boonie VD", "helmet", WIDE, 0.12, 2600)
add("hat_boonie_tn", "Tan Boonie Hat", "Boonie TN", "helmet", WIDE, 0.12, 2400)
add("hat_boonie_wd", "Woodland Boonie Hat", "Boonie WL", "helmet", WIDE, 0.12, 2600)
add("hat_mole_hood", "Deep Sackcloth Hood", "Hood SC", "helmet", SMALL, 0.3, 1600)
add("hat_patrol", "Patrol Cap", "Patrol cap", "helmet", WIDE, 0.1, 2000)
add("hat_cordon_hood", "Hood of a Cordon Coat", "Hood", "helmet", SMALL, 0.3, 3200)
add("hat_cordon_hood_gy", "Hood of a Grey Cordon Coat", "Hood GY", "helmet", SMALL, 0.3, 3200)
add("hat_railway", "Railway Cap", "Rail cap", "helmet", WIDE, 0.25, 24000).trophy = true
add("hat_shemagh_wrap", "Shemagh Headwrap", "Headwrap", "helmet", SMALL, 0.15, 2400)
add("hat_ushanka", "Fur Hat", "Fur hat", "helmet", BIG, 0.35, 5200)
add("hat_watchcap", "Coyote Watch Cap", "Watch cap", "helmet", SMALL, 0.08, 1500)
add("hat_widebrim", "Undertaker's Hat", "Wide brim", "helmet", WIDE, 0.3, 32000).trophy = true

-- `hearing` is how much louder quiet sounds get, `bangs` how much of a bang
-- still gets through.
local function headset(
	id: string,
	name: string,
	short: string,
	weight: number,
	price: number,
	hearing: number,
	bangs: number
)
	local def = add(`headset_{id}`, name, short, "headset", BIG, weight, price)
	def.hearing, def.bangs = hearing, bangs
end
headset("quillmere_c3", "Quillmere Comline III", "Comline III", 0.4, 28000, 1.2, 0.5)
headset("quillmere_c4", "Quillmere Comline IV", "Comline IV", 0.42, 34000, 1.25, 0.4)
headset("quillmere_c5", "Quillmere Comline V", "Comline V", 0.44, 48000, 1.35, 0.4)
headset("strake_freeman", "Strake Freeman V", "Freeman", 0.43, 42000, 1.35, 0.7)
headset("strake_g1_mic", "Strake G-1 Comms", "G-1", 0.4, 30000, 1.25, 0.6)
headset("tolvane_bastion", "Tolvane Bastion", "Bastion", 0.42, 36000, 1.2, 0.15)
headset("tolvane_supra", "Tolvane Supra", "Supra", 0.38, 24000, 1.15, 0.35)

-- `shade` is how much of a flash they keep out of the eyes.
local function shaded(
	id: string,
	name: string,
	short: string,
	slot: Types.Slot,
	size: any,
	weight: number,
	price: number,
	shade: number
)
	add(id, name, short, slot, size, weight, price).shade = shade
end
shaded("eyes_ostrin_roamer", "Ostrin Roamer", "Roamer", "eyes", SMALL, 0.04, 3200, 0.15)
shaded("eyes_ostrin_navigator", "Ostrin Navigator", "Navigator", "eyes", SMALL, 0.03, 3800, 0.18)
shaded(
	"eyes_lumivane_dustround",
	"Lumivane Round Dust Goggles",
	"Dust goggles",
	"eyes",
	SMALL,
	0.12,
	4200,
	0.22
)
shaded("eyes_mine_goggles", "Old Mine Goggles", "Mine goggles", "eyes", SMALL, 0.15, 3600, 0.3)
shaded("eyes_ostrin_diffract", "Ostrin Diffract", "Diffract", "eyes", SMALL, 0.05, 5000, 0.22)
shaded("eyes_ostrin_canister", "Ostrin Canister Sunglasses", "Canister", "eyes", SMALL, 0.04, 5600, 0.25)
shaded("eyes_lumivane_crossline", "Lumivane Crossline", "Crossline", "eyes", SMALL, 0.05, 6200, 0.28)
shaded("eyes_ostrin_jshield", "Ostrin J-Shield", "J-Shield", "eyes", SMALL, 0.05, 7000, 0.31)
shaded("eyes_lumivane_otw", "Lumivane OTW Goggles", "OTW", "eyes", WIDE, 0.18, 8200, 0.36)
shaded("eyes_ostrin_lowline", "Ostrin Lowline Goggles", "Lowline", "eyes", WIDE, 0.18, 9600, 0.4)
shaded("eyes_lumivane_gk50", "Lumivane GK-50 Goggles", "GK-50", "eyes", WIDE, 0.2, 11000, 0.45)

shaded("face_grimwald_gp5", "Grey Grimwald GP-5 Gas Mask", "GP-5 GY", "face", BIG, 0.9, 9000, 0.25)
shaded(
	"face_grimwald_gp5_smoke",
	"Grimwald GP-5 Gas Mask with Smoked Glass",
	"GP-5 SG",
	"face",
	BIG,
	0.9,
	10500,
	0.4
)
add("face_hollowmere_bala", "Black Hollowmere Fleece Balaclava", "Fleece", "face", SMALL, 0.1, 3400)
add("face_hollowmere_kv_open", "Olive Hollowmere KV Hood", "KV OD", "face", SMALL, 0.08, 2800)
add("face_hollowmere_neoprene", "Hollowmere Neoprene Half Mask", "Neoprene", "face", SMALL, 0.08, 2200)
add("face_hollowmere_shemagh", "Olive Hollowmere Shemagh", "Shemagh", "face", SMALL, 0.15, 2600)
add("face_hollowmere_ski", "Black Hollowmere Knit Ski Mask", "Knit BK", "face", SMALL, 0.08, 2400)
add("face_hollowmere_veil", "Hollowmere Camouflage Veil", "Veil", "face", SMALL, 0.12, 3800)
shaded("face_strake_m50", "Black Strake M-50 Gas Mask", "M-50 BK", "face", BIG, 0.8, 15000, 0.4)
add("face_miner_rag", "Miner's Dust Cloth", "Dust cloth", "face", SMALL, 0.05, 700)
shaded("face_mole_wrap", "Rags with Blackened Goggles", "Rags", "face", SMALL, 0.25, 2600, 0.5)
add("face_strake_mesh", "Strake Steel Mesh Mask", "Mesh mask", "face", SMALL, 0.2, 3600)
add("face_strake_respirator", "Black Strake Half Respirator", "Half mask BK", "face", SMALL, 0.3, 4200)

add("hp_strake_g24", "Strake G-24 Night Vision Mount", "G-24", "mount", SMALL, 0.16, 18000)
add("hp_nvg_m14", "Lumivane M-14 Monocular", "M-14", "nightVision", SMALL, 0.35, 78000)
add("hp_nvg_b7", "Lumivane B-7 Night Vision", "B-7", "nightVision", WIDE, 0.6, 95000)
add("hp_nvg_d31", "Lumivane D-31 Binocular", "D-31", "nightVision", WIDE, 0.55, 150000)
add("hp_quad18_nvg", "Lumivane Quad-18", "Q-18", "nightVision", WIDE, 0.9, 260000)
add("hp_thermal_mono", "Lumivane T-1 Thermal Monocular", "T-1", "nightVision", SMALL, 0.35, 180000)
add("hp_light_k1", "Lumivane K1 Helmet Light", "K1", "light", SMALL, 0.08, 7000)
add("hp_light_surge", "Lumivane Surge Helmet Light", "Surge", "light", SMALL, 0.1, 9500)
add("hp_light_duo", "Lumivane Duo Helmet Light", "Duo", "light", SMALL, 0.06, 6000)
add("hp_cover_caiman", "Veldt Badger Helmet Cover", "Cover VD", "cover", SMALL, 0.1, 5500)
add("hp_cover_mesh", "Mesh Helmet Net", "Helmet net", "cover", SMALL, 0.1, 2400)
add("hp_cover_scrim", "Scrim Helmet Net", "Scrim", "cover", SMALL, 0.2, 3800)

local function guard(
	id: string,
	name: string,
	short: string,
	slot: Types.Slot,
	size: { w: number, h: number },
	weight: number,
	price: number,
	class: number,
	durability: number,
	covers: { Types.Area }
)
	add(id, name, short, slot, size, weight, price).armor =
		{ class = class, durability = durability, zones = { "head" }, covers = covers, ricochet = 0.3 }
end
local FACE: { Types.Area } = { "face", "jaw" }
guard("hp_mandible", "Strake Jaw Guard", "Jaw", "jaw", WIDE, 0.5, 26000, 3, 24, { "jaw" })
guard("hp_ear_covers", "Strake Ear Plates", "Ear plates", "ears", WIDE, 0.4, 22000, 3, 24, { "ears" })
guard("hp_upplate", "Varrow Helmet Armor Plate", "Helmet plate", "plate", BIG, 0.9, 48000, 4, 30, { "top" })
guard("hp_faceshield_clear", "Strake Face Shield", "Face shield", "visor", BIG, 0.9, 32000, 2, 26, FACE)
guard("hp_hc4_visor", "HC-4 Visor", "HC-4 Vis", "visor", BIG, 1, 36000, 3, 30, FACE)
guard("hp_k63_visor", "K-63 Armored Visor", "K-63 Vis", "visor", BIG, 1.3, 40000, 4, 34, FACE)
guard("hp_lynx_visor", "Black Lynx Armored Visor", "LynxV BK", "visor", BIG, 1.4, 38000, 4, 34, FACE)
guard("hp_lynx_visor_od", "Olive Lynx Armored Visor", "LynxV OD", "visor", BIG, 1.4, 38000, 4, 34, FACE)
guard("hp_anvil_visor", "Anvil Faceplate", "AnvilFce", "visor", BIG, 1.6, 66000, 5, 44, FACE)

-- A part fits a helmet when its model knows how to sit there. Night vision
-- goes on a mount, which then goes on the helmet.
for _, part in list do
	local shape = Shapes.get(part.id)
	if shape == nil or shape.fits == nil then
		continue
	end
	local fits = {}
	for _, host in list do
		local takes = if shape.mount then host.id == shape.mount else Shapes.seat(host.id, part.id) ~= nil
		if takes then
			table.insert(fits, host.id)
			local slots: { Types.Slot } = host.partSlots or {}
			if table.find(slots, part.slots[1]) == nil then
				table.insert(slots, part.slots[1])
			end
			host.partSlots = slots
		end
	end
	part.fits = fits
end

return list
