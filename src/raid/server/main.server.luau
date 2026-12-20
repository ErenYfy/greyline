--!strict
-- Raid server entry point: builds the map, spawns loot, runs combat,
-- extraction and the raid timer, and settles each player's result.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local TeleportService = game:GetService("TeleportService")

local Ammo = require(ReplicatedStorage.Shared.Ammo)
local ArtAssets = require(ReplicatedStorage.Shared.ArtAssets)
local Config = require(ReplicatedStorage.Shared.Config)
local EquipSlots = require(ReplicatedStorage.Shared.EquipSlots)
local Grid = require(ReplicatedStorage.Shared.Grid)
local Items = require(ReplicatedStorage.Shared.Items)
local Health = require(ReplicatedStorage.Shared.Health)
local Magazine = require(ReplicatedStorage.Shared.Magazine)
local Net = require(ReplicatedStorage.Shared.Net)
local GearLook = require(ReplicatedStorage.Shared.GearLook)
local GearMods = require(ReplicatedStorage.Shared.GearMods)
local Types = require(ReplicatedStorage.Shared.Types)
local WeaponMods = require(ReplicatedStorage.Shared.WeaponMods)
local Weapons = require(ReplicatedStorage.Shared.Weapons)
local Inventory = require(ServerScriptService.Common.Inventory)
local InventoryRemotes = require(ServerScriptService.Common.InventoryRemotes)
local ItemUse = require(ServerScriptService.Common.ItemUse)
local AssetRig = require(ServerScriptService.Common.AssetRig)
local MagLoading = require(ServerScriptService.Common.MagLoading)
local GearOps = require(ServerScriptService.Common.GearOps)
local ModOps = require(ServerScriptService.Common.ModOps)
local Operator = require(ServerScriptService.Common.Operator)
local PlayerData = require(ServerScriptService.Common.PlayerData)
local RateLimiter = require(ServerScriptService.Common.RateLimiter)
local Combat = require(script.Parent.Combat)
local MeleeCombat = require(script.Parent.MeleeCombat)
local Movement = require(script.Parent.Movement)
local RaidHealth = require(script.Parent.RaidHealth)
local Extraction = require(script.Parent.Extraction)
local Greybox = require(script.Parent.Greybox)
local Locks = require(script.Parent.Locks)
local LootSpawner = require(script.Parent.LootSpawner)
local RaidPlayers = require(script.Parent.RaidPlayers)
local WorldContainers = require(script.Parent.WorldContainers)
local CoverPoints = require(script.Parent.AI.CoverPoints)
local Director = require(script.Parent.AI.Director)
local Noise = require(script.Parent.AI.Noise)
local Npc = require(script.Parent.AI.Npc)
local Senses = require(script.Parent.AI.Senses)

local IDS = { "rig", "pockets", "backpack", "secure" }
local ALLOWED = {
	pockets = true,
	backpack = true,
	secure = true,
	["slot:primary"] = true,
	["slot:primary2"] = true,
	["slot:holster"] = true,
	["slot:backpack"] = true,
	["slot:helmet"] = true,
	["slot:armor"] = true,
	["slot:rig"] = true,
	["slot:headset"] = true,
	["slot:faceCover"] = true,
	["slot:eyewear"] = true,
	["slot:armband"] = true,
	["slot:melee"] = true,
	rig = true,
}

local rng = Random.new()
local built = Greybox.build()
local lootCount = LootSpawner.spawn(built.loot, rng)
print(`[Greyline] Halvard greybox built: {#built.loot} loot spots, {lootCount} items`)

RaidPlayers.start()
WorldContainers.start()

-- AI: cover needs the built map and crates; senses before NPCs; the director spawns them.
print(`[Greyline] AI cover points: {CoverPoints.scan()}`)
Senses.start()
Npc.start()
Director.start(built)

local function pushInventory(player: Player)
	InventoryRemotes.push(player, IDS)
end

Locks.start(built.doors, { pushInventory = pushInventory })
Locks.onDoor(function(e)
	Noise.emit(e.position, "door", if e.by then e.by.Character else nil)
end)

-- Spawn points rotate so players don't land on each other.
local nextSpawn = rng:NextInteger(1, #built.spawns)
local function takeSpawn(): CFrame
	local cf = built.spawns[nextSpawn]
	nextSpawn = nextSpawn % #built.spawns + 1
	return cf
end

local function returnToHideout(player: Player)
	if Config.PlaceIds.Hideout == 0 then
		return -- Studio: stay on the result screen
	end
	local ok, err = pcall(function()
		TeleportService:TeleportAsync(Config.PlaceIds.Hideout, { player })
	end)
	if not ok then
		warn(`[Raid] return teleport failed for {player.UserId}: {err}`)
	end
end

local function finish(player: Player, result: "extracted" | "killed" | "mia", detail: string?)
	local state = RaidPlayers.get(player)
	local data = PlayerData.get(player)
	if state == nil or state.finished then
		return
	end
	state.finished = true
	state.extracted = result == "extracted"
	if data ~= nil then
		if result == "extracted" then
			data.stats.extracts += 1
			data.xp += 250
		else
			data.stats.deaths += 1
		end
		data.activeRaid = nil
	end
	WorldContainers.close(player)
	Net.fireClient("RaidResult", player, { result = result, detail = detail })
	pushInventory(player)
end

-- Death: everything carried drops into a searchable body; the secure container stays.
local function onDied(player: Player, character: Model)
	local state = RaidPlayers.get(player)
	local data = PlayerData.get(player)
	RaidHealth.remove(player)
	ItemUse.cancel(player)
	if state == nil or state.finished or data == nil then
		return
	end
	state.alive = false
	local lost = Inventory.stripCarried(data)
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local position = if root then root.Position else Vector3.zero
	local body = Instance.new("Part")
	body.Name = "Body"
	body.Anchored = true
	body.CanCollide = false
	body.Size = Vector3.new(2, 1, 5)
	body.Color = Color3.fromRGB(70, 74, 64)
	body.Material = Enum.Material.Fabric
	body.CFrame = CFrame.new(position.X, position.Y - 2.5, position.Z)
	local grid = WorldContainers.create(`Body of {player.DisplayName}`, body, 10, 12, "Search", false)
	WorldContainers.fill(grid, lost)
	finish(player, "killed", nil)
end

-- Worn gear on the body, redrawn when any worn slot's look changes.
local shownGear: { [Player]: { character: Model, key: string } } = {}
local function showGear(player: Player, character: Model?)
	local data = PlayerData.get(player)
	if data == nil or character == nil then
		return
	end
	local l = data.loadout
	local preset = Operator.preset(character:GetAttribute("Outfit") :: string?)
	-- Worn kit: the equipped item's look, else the preset's cosmetic.
	local worn = EquipSlots.wornLooks(l :: any, preset :: any, Items.get)
	local look: GearLook.Loadout = {
		faceCover = worn.faceCover,
		eyewear = worn.eyewear,
		headset = worn.headset,
		armband = worn.armband,
		melee = worn.melee,
		-- The preset's NVG add-on only while the helmet has no fitted parts.
		helmetAddon = if l.helmet ~= nil and l.helmet.mods ~= nil then nil else preset.helmetAddon,
		kneepads = preset.kneepads,
		helmet = if l.helmet then l.helmet.defId else nil,
		armor = if l.armor then l.armor.defId else nil,
		rig = if l.rig then l.rig.defId else nil,
		backpack = if l.backpack then l.backpack.defId else nil,
		parts = GearMods.lookParts(l :: any),
	}
	local key = table.concat({
		look.helmet or "",
		look.armor or "",
		look.rig or "",
		look.backpack or "",
		look.faceCover or "",
		look.eyewear or "",
		look.headset or "",
		look.armband or "",
		look.melee or "",
		look.helmetAddon or "",
		GearMods.lookKey(look.parts or {}),
	}, "|")
	local shown = shownGear[player]
	if shown ~= nil and shown.character == character and shown.key == key then
		return
	end
	shownGear[player] = { character = character, key = key }
	GearLook.apply(character, look)
end
task.spawn(function()
	while true do
		task.wait(1)
		for _, player in Players:GetPlayers() do
			showGear(player, player.Character)
		end
	end
end)
Players.PlayerRemoving:Connect(function(player)
	shownGear[player] = nil
end)

-- Studio only: every operator preset in a ring around the first spawn,
-- in full kit, to look at uniforms and gear.
local mannequinsPlaced = false
local MANNEQUIN_KIT = {
	{ helmet = "helmet_ballistic", armor = "vest_plate", rig = nil, backpack = "daypack" },
	{ helmet = "helmet_cap", armor = "vest_soft", rig = "rig_strap", backpack = nil },
	{ helmet = "helmet_visor", armor = "vest_heavy", rig = nil, backpack = nil },
	{ helmet = "helmet_ballistic", armor = nil, rig = "rig_tactical", backpack = "daypack" },
	{ helmet = "helmet_cap", armor = "vest_plate", rig = "rig_strap", backpack = nil },
	{ helmet = "helmet_ballistic", armor = "vest_plate", rig = nil, backpack = nil },
}
local function placeMannequins(at: CFrame)
	if mannequinsPlaced or not RunService:IsStudio() or not Config.Debug.StudioMannequins then
		return
	end
	mannequinsPlaced = true
	local folder = Instance.new("Folder")
	folder.Name = "Mannequins"
	folder.Parent = workspace
	local count = #Operator.PRESETS
	for i, preset in Operator.PRESETS do
		local model = Players:CreateHumanoidModelFromDescription(
			Operator.description(preset.id),
			Enum.HumanoidRigType.R15
		)
		model.Name = preset.id
		Operator.dress(model, preset.id)
		local kit = MANNEQUIN_KIT[(i - 1) % #MANNEQUIN_KIT + 1]
		-- Config.Debug.MannequinHelmet: every mannequin wears that helmet
		-- (bare, no add-ons) to check new helmet art.
		local testHelmet = Config.Debug.MannequinHelmet
		local gear: GearLook.Loadout = {
			helmet = testHelmet or kit.helmet,
			armor = kit.armor,
			rig = kit.rig,
			backpack = kit.backpack,
			faceCover = preset.faceCover,
			eyewear = preset.eyewear,
			headset = preset.headset,
			helmetAddon = if testHelmet then nil else preset.helmetAddon,
			kneepads = preset.kneepads,
		}
		local root = model:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root ~= nil then
			root.Anchored = true
		end
		-- A ring around the spawn, facing in, so some are in view whichever
		-- way the camera starts.
		local angle = (i - 1) / count * math.pi * 2
		local spot = at.Position + Vector3.new(math.cos(angle) * 12, 0, math.sin(angle) * 12)
		model:PivotTo(CFrame.lookAt(spot, Vector3.new(at.Position.X, spot.Y, at.Position.Z)))
		GearLook.apply(model, gear)
		model.Parent = folder
	end
	-- Turn them slowly on the spot so every side can be seen.
	RunService.Heartbeat:Connect(function(dt)
		for _, model in folder:GetChildren() do
			if model:IsA("Model") then
				model:PivotTo(model:GetPivot() * CFrame.Angles(0, math.rad(30) * dt, 0))
			end
		end
	end)
end

local function spawnCharacter(player: Player)
	local state = RaidPlayers.get(player)
	if state == nil then
		return
	end
	-- Everyone plays the same plain operator, never their Roblox avatar.
	local outfitId: string? = if RunService:IsStudio() then Config.Debug.StudioOutfit else nil
	player:LoadCharacterWithHumanoidDescription(Operator.description(outfitId))
	local character = player.Character
	if character == nil then
		return
	end
	Operator.dress(character, outfitId)
	showGear(player, character)
	local spawnAt = takeSpawn()
	character:PivotTo(spawnAt)
	placeMannequins(spawnAt)
	state.alive = true
	local humanoid = character:WaitForChild("Humanoid") :: Humanoid
	humanoid.BreakJointsOnDeath = false
	RaidHealth.init(player)
	Movement.reset(player)
	if RunService:IsStudio() and Config.Debug.StudioTestWounds then
		-- Studio only: wound the player a few seconds in so meds and the HUD can be tested.
		task.delay(4, function()
			local health = RaidHealth.get(player)
			if health == nil then
				return
			end
			local now = os.clock()
			local always = function()
				return 0
			end
			local wound = { damage = 30, lightBleedChance = 1, heavyBleedChance = 0, fractureChance = 1 }
			Health.applyHit(health, "leftArm", wound, now, always)
			Health.applyHit(
				health,
				"rightLeg",
				{ damage = 20, lightBleedChance = 0, heavyBleedChance = 1, fractureChance = 0 },
				now,
				always
			)
			RaidHealth.changed(player)
		end)
	end
	humanoid.Died:Connect(function()
		onDied(player, character)
	end)
	-- Draw the primary if there is one, else the slung primary, else the sidearm.
	local data = PlayerData.get(player)
	if data ~= nil then
		local l = data.loadout
		Combat.equip(
			player,
			if l.primary
				then "primary"
				elseif l.primary2 then "primary2"
				elseif l.holster then "holster"
				else nil
		)
	end
end

-- Magazine and ammo for each primary the Studio test kit can hand out.
local STUDIO_PRIMARY_KIT: { [string]: { mag: string, ammo: string, mods: { [string]: string }? } } = {
	ar556_sentry = {
		mag = "mag_ar_30",
		ammo = "ammo_556_fmj",
		mods = {
			optic = "optic_holo_box",
			["barrel/muzzle"] = "supp_556",
			["handguard/rail_bottom"] = "grip_vert_post",
			["handguard/rail_right"] = "tac_light",
		},
	},
	k45_bramble = {
		mag = "mag_k45_25",
		ammo = "ammo_45_fmj",
		mods = {
			optic = "optic_rd_pip",
			muzzle = "supp_9_45",
			foregrip = "grip_angle_fin",
			tactical = "tac_laser",
		},
	},
	m12_harrow = { mag = "mag_m12_tube", ammo = "ammo_12_buck" },
	sr308_longrun = {
		mag = "mag_sr308_20",
		ammo = "ammo_308_fmj",
		mods = { optic = "optic_4x_tube", ["barrel/muzzle"] = "supp_308" },
	},
	b338_ridge = { mag = "mag_b338_5", ammo = "ammo_338_fmj" },
}

type StudioKit = { mag: string, ammo: string, mods: { [string]: string }? }

-- Kit for any gun: its own entry above, else its factory magazine and the
-- first FMJ-type round of its caliber (so every new gun can be tried).
local function studioKit(weaponId: string): StudioKit?
	local kit = STUDIO_PRIMARY_KIT[weaponId]
	if kit ~= nil then
		return kit
	end
	local stats = Weapons.get(weaponId)
	if stats == nil then
		return nil
	end
	local rounds = Ammo.forCaliber(stats.caliber)
	local pick = rounds[1]
	for _, round in rounds do
		if string.find(round.id, "fmj", 1, true) then
			pick = round
			break
		end
	end
	return if pick ~= nil then { mag = stats.defaultMag, ammo = pick.id } else nil
end

-- Studio test guns come with some attachments fitted, to see the art.
local function fitStudioMods(
	player: Player,
	weapon: Types.ItemInstance,
	mods: { [string]: string }?
): Types.ItemInstance
	for path, partId in mods or {} do
		if WeaponMods.canAttach(weapon, path, partId) then
			weapon = WeaponMods.attach(weapon, path, PlayerData.createItem(player, partId, nil, false))
		else
			warn(`[Greyline] Studio: {partId} does not fit {weapon.defId} at {path}`)
		end
	end
	return weapon
end

-- Studio only: an empty loadout gets a test kit so the raid place can be tested on its own.
local function studioTestKit(player: Player, data: PlayerData.ProfileData)
	if not RunService:IsStudio() or data.loadout.primary ~= nil then
		return
	end
	local function item(defId: string, stack: number?): Types.ItemInstance
		return PlayerData.createItem(player, defId, stack, false)
	end
	local function loadedMag(defId: string, ammoId: string): Types.ItemInstance
		local mag = item(defId)
		Magazine.push(mag, ammoId, Magazine.capacity(mag))
		return mag
	end
	-- A StudioPrimary attribute on Workspace overrides Config, so guns can be
	-- swapped between play tests without a rebuild.
	local override = workspace:GetAttribute("StudioPrimary")
	local primaryId = if type(override) == "string" then override else Config.Debug.StudioPrimary
	local chosen = studioKit(primaryId)
	local kit = chosen or STUDIO_PRIMARY_KIT.ar556_sentry
	local rifle = fitStudioMods(player, item(if chosen then primaryId else "ar556_sentry"), kit.mods)
	rifle.mag = loadedMag(kit.mag, kit.ammo)
	rifle.chambered = Magazine.pop(rifle.mag :: Types.ItemInstance)
	data.loadout.primary = rifle
	-- A second primary slung on the back (key 2), a different kind of gun
	-- from the first so switching is easy to see.
	local secondId = if primaryId == "m12_harrow" then "k45_bramble" else "m12_harrow"
	local secondKit = studioKit(secondId)
	local secondAmmo: string? = nil
	if secondKit ~= nil then
		local second = fitStudioMods(player, item(secondId), secondKit.mods)
		second.mag = loadedMag(secondKit.mag, secondKit.ammo)
		second.chambered = Magazine.pop(second.mag :: Types.ItemInstance)
		data.loadout.primary2 = second
		secondAmmo = secondKit.ammo
	end
	local pistol = item("p9_warden")
	pistol.mag = loadedMag("mag_p9_15", "ammo_9mm_fmj")
	pistol.chambered = Magazine.pop(pistol.mag :: Types.ItemInstance)
	data.loadout.holster = pistol
	data.loadout.helmet = item("helmet_cap")
	data.loadout.armor = item("vest_plate")
	-- One of each worn-kit slot (the steel mask so face armor can be tested).
	data.loadout.headset = item("headset_relay")
	data.loadout.faceCover = item("face_visage")
	data.loadout.eyewear = item("eyes_shade2")
	data.loadout.armband = item("armband_blue")
	data.loadout.melee = item("melee_k4")
	data.loadout.backpack = item("daypack")
	local rig = item("rig_tactical")
	data.loadout.rig = rig
	local rigGrid = rig.contents :: Types.GridState
	Grid.autoPlace(rigGrid, loadedMag("mag_ar_30", "ammo_556_ap"))
	Grid.autoPlace(rigGrid, loadedMag("mag_ar_20", "ammo_556_sp"))
	Grid.autoPlace(rigGrid, loadedMag("mag_p9_15", "ammo_9mm_hp"))
	Grid.autoPlace(rigGrid, item("mag_ar_30")) -- empty, to try loading by hand
	Grid.autoPlace(data.loadout.pockets, item(kit.ammo, 60))
	Grid.autoPlace(data.loadout.pockets, item("bandage"))
	Grid.autoPlace(data.loadout.pockets, item("tourniquet"))
	Grid.autoPlace(data.loadout.pockets, item("splint"))
	local pack = data.loadout.backpack
	if pack ~= nil and pack.contents ~= nil then
		for _, id in { "medkit_field", "painkillers", "surgery_kit", "water_bottle", "energy_bar" } do
			Grid.autoPlace(pack.contents, item(id))
		end
		if secondAmmo ~= nil then
			Grid.autoPlace(pack.contents, item(secondAmmo, 20))
		end
		-- Spare parts to try in the modding panel.
		for _, id in { "optic_rd_pip", "optic_holo_box", "optic_4x_tube" } do
			Grid.autoPlace(pack.contents, item(id))
		end
	end
end

-- Studio only: K on the client swaps the test-kit primary (slot "primary",
-- never the slung primary2) for the next gun, loaded, so every gun can be
-- tried in one play test.
local STUDIO_PRIMARY_ORDER = { "ar556_sentry", "k45_bramble", "m12_harrow", "sr308_longrun", "b338_ridge" }
-- Then every other primary, in data order (batch 2 guns included).
for _, stats in Weapons.all() do
	local def = Items.get(stats.itemId)
	if def ~= nil and def.slot == "primary" and table.find(STUDIO_PRIMARY_ORDER, stats.itemId) == nil then
		table.insert(STUDIO_PRIMARY_ORDER, stats.itemId)
	end
end
-- Handguns for J (Studio): every handgun in data order.
local STUDIO_HANDGUN_ORDER: { string } = {}
for _, stats in Weapons.all() do
	local def = Items.get(stats.itemId)
	if def ~= nil and def.slot == "holster" then
		table.insert(STUDIO_HANDGUN_ORDER, stats.itemId)
	end
end
-- Guns with imported art come first in both cycles (stable within each
-- group), so newly imported art is a few key presses away.
local function artFirst(order: { string })
	local withArt, without = {}, {}
	for _, id in order do
		table.insert(if ArtAssets.find("Weapons", id) ~= nil then withArt else without, id)
	end
	table.clear(order)
	table.move(withArt, 1, #withArt, 1, order)
	table.move(without, 1, #without, #withArt + 1, order)
end
artFirst(STUDIO_PRIMARY_ORDER)
artFirst(STUDIO_HANDGUN_ORDER)

-- Studio: swap the gun in `slot` for the next one in `order`, with a mag and
-- spare ammo, and draw it.
local function studioCycle(player: Player, slot: "primary" | "holster", order: { string })
	local data = PlayerData.get(player)
	if data == nil or #order == 0 then
		return
	end
	local held = if slot == "primary" then data.loadout.primary else data.loadout.holster
	local current = if held then held.defId else ""
	local nextId = order[1]
	for i, id in order do
		if id == current then
			nextId = order[i % #order + 1]
			break
		end
	end
	local kit = studioKit(nextId)
	if kit == nil then
		return
	end
	local gun = fitStudioMods(player, PlayerData.createItem(player, nextId, nil, false), kit.mods)
	local mag = PlayerData.createItem(player, kit.mag, nil, false)
	Magazine.push(mag, kit.ammo, Magazine.capacity(mag))
	gun.mag = mag
	gun.chambered = Magazine.pop(mag)
	if slot == "primary" then
		data.loadout.primary = gun
	else
		data.loadout.holster = gun
	end
	local pockets = data.loadout.pockets
	Grid.autoPlace(pockets, PlayerData.createItem(player, kit.ammo, 30, false))
	pushInventory(player)
	Combat.equip(player, slot)
	print(`[Greyline] Studio: {slot} is now {nextId}`)
end

if RunService:IsStudio() then
	local cycle = Instance.new("RemoteEvent")
	cycle.Name = "StudioCyclePrimary"
	cycle.Parent = ReplicatedStorage
	cycle.OnServerEvent:Connect(function(player: Player)
		studioCycle(player, "primary", STUDIO_PRIMARY_ORDER)
	end)
	local cycleHandgun = Instance.new("RemoteEvent")
	cycleHandgun.Name = "StudioCycleHolster"
	cycleHandgun.Parent = ReplicatedStorage
	cycleHandgun.OnServerEvent:Connect(function(player: Player)
		studioCycle(player, "holster", STUDIO_HANDGUN_ORDER)
	end)
end

-- Studio hold tour (Config.Debug.HoldTour seconds per gun, 0 = off): every
-- primary, then every handgun, is drawn in turn so each hold can be captured
-- in screenshots without touching the keyboard.
local function holdTour(player: Player)
	local seconds = Config.Debug.HoldTour
	if seconds <= 0 or not RunService:IsStudio() then
		return
	end
	task.delay(8, function()
		for _, pass in { { "primary", STUDIO_PRIMARY_ORDER }, { "holster", STUDIO_HANDGUN_ORDER } } do
			local slot = pass[1] :: "primary" | "holster"
			local order = pass[2] :: { string }
			-- Only guns drawn from art: stand-ins get remodelled anyway.
			local count = 0
			for _, id in order do
				if ArtAssets.find("Weapons", id) ~= nil then
					count += 1
				end
			end
			for _ = 1, count do
				if player.Parent == nil then
					return
				end
				studioCycle(player, slot, order)
				task.wait(seconds)
			end
		end
		print("[Greyline] Studio: hold tour done")
	end)
end

PlayerData.onLoaded(function(player, data)
	studioTestKit(player, data)
	holdTour(player)
	data.activeRaid = "Raid_Halvard"
	RaidPlayers.add(player)
	Net.fireClient("RaidInfo", player, Extraction.info())
	pushInventory(player)
	spawnCharacter(player)
end)

-- Leaving mid-raid (disconnect, menu) counts as death: carried gear is lost.
PlayerData.onReleasing(function(player, data)
	local state = RaidPlayers.get(player)
	if state ~= nil and not state.finished then
		Inventory.stripCarried(data)
		data.stats.deaths += 1
		data.activeRaid = nil
	end
end)

AssetRig.start()
PlayerData.start()

Combat.start(function(player)
	pushInventory(player)
end)
MeleeCombat.start()

RaidHealth.start({ onArmorChanged = pushInventory })
ItemUse.start({
	pushInventory = pushInventory,
	getHealth = function(player)
		local state = RaidPlayers.get(player)
		if state == nil or not state.alive or state.finished then
			return nil
		end
		return RaidHealth.get(player)
	end,
	onHealthChanged = RaidHealth.changed,
	allowUse = true,
})
MagLoading.start({
	ids = IDS,
	pushInventory = pushInventory,
	canAct = function(player)
		local state = RaidPlayers.get(player)
		return state ~= nil and state.alive and not state.finished
	end,
})
ModOps.start(pushInventory, {
	ids = IDS,
	canAct = function(player)
		local state = RaidPlayers.get(player)
		return state ~= nil and state.alive and not state.finished
	end,
	weaponBusy = Combat.weaponBusy,
	onChanged = Combat.refresh,
})
GearOps.start(pushInventory, {
	ids = IDS,
	canAct = function(player)
		local state = RaidPlayers.get(player)
		return state ~= nil and state.alive and not state.finished
	end,
	onChanged = function(player)
		Combat.refresh(player)
		showGear(player, player.Character)
	end,
})
Movement.start()

InventoryRemotes.start({
	ids = IDS,
	context = function(player)
		local state = RaidPlayers.get(player)
		if state == nil or not state.alive or state.finished then
			return nil
		end
		return {
			allowed = ALLOWED,
			world = WorldContainers.resolver(player),
			canTake = WorldContainers.canTake(player),
			onPut = WorldContainers.onPut(player),
			onLooted = function(item)
				item.foundInRaid = true
			end,
		}
	end,
	onChanged = function(player, fromId, toId)
		for _, id in { fromId, toId } do
			if string.sub(id, 1, 6) == "world:" then
				WorldContainers.changed(string.sub(id, 7))
			end
		end
		Combat.refresh(player)
	end,
	quickTargets = function(player, fromId)
		if string.sub(fromId, 1, 6) == "world:" then
			return {
				"slot:primary",
				"slot:primary2",
				"slot:holster",
				"slot:helmet",
				"slot:armor",
				"slot:rig",
				"slot:backpack",
				"slot:headset",
				"slot:faceCover",
				"slot:eyewear",
				"slot:armband",
				"slot:melee",
				"rig",
				"pockets",
				"backpack",
			}
		end
		-- Out of own gear: into the searched container if one is open, else between bags.
		local open = WorldContainers.openId(player)
		if open ~= nil then
			return { `world:{open}` }
		end
		return { "rig", "pockets", "backpack" }
	end,
})

Net.listen("CloseContainer", RateLimiter.new(4, 8), function(player: Player)
	WorldContainers.close(player)
end)

Net.handle("ReturnToHideout", RateLimiter.new(0.5, 2), function(player: Player)
	local state = RaidPlayers.get(player)
	if state == nil or not state.finished then
		return false
	end
	returnToHideout(player)
	return true
end)

Extraction.start(built.extracts, rng, function(player, name)
	RaidHealth.remove(player)
	ItemUse.cancel(player)
	local character = player.Character
	finish(player, "extracted", name)
	if character ~= nil then
		character:Destroy()
	end
	task.delay(4, returnToHideout, player)
end, function(player)
	RaidHealth.remove(player)
	ItemUse.cancel(player)
	local data = PlayerData.get(player)
	if data ~= nil then
		Inventory.stripCarried(data)
	end
	local character = player.Character
	finish(player, "mia", nil)
	if character ~= nil then
		character:Destroy()
	end
end)

print(`[Greyline] Raid server ready ({Config.Raid.DurationSeconds // 60} min raids)`)
