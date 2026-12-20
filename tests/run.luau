--!strict
-- Runs all pure-Luau specs under Lune: `lune run tests/run`
local process = require("@lune/process")

local specs = {
	AILoadouts = require("./AILoadouts.spec"),
	AimModel = require("./AimModel.spec"),
	EquipSlots = require("./EquipSlots.spec"),
	Arsenal = require("./Arsenal.spec"),
	ArmorSlots = require("./ArmorSlots.spec"),
	Ballistics = require("./Ballistics.spec"),
	Batch3 = require("./Batch3.spec"),
	BehaviorTree = require("./BehaviorTree.spec"),
	GearArt = require("./GearArt.spec"),
	GearMods = require("./GearMods.spec"),
	GearPrep = require("./GearPrep.spec"),
	GearSlots = require("./GearSlots.spec"),
	GearSources = require("./GearSources.spec"),
	GunParts = require("./GunParts.spec"),
	Grid = require("./Grid.spec"),
	GunFeel = require("./GunFeel.spec"),
	Gunsmith = require("./Gunsmith.spec"),
	Health = require("./Health.spec"),
	Hearing = require("./Hearing.spec"),
	HitZones = require("./HitZones.spec"),
	HudAmmo = require("./HudAmmo.spec"),
	Items = require("./Items.spec"),
	ItemVariants = require("./ItemVariants.spec"),
	Keys = require("./Keys.spec"),
	LootTables = require("./LootTables.spec"),
	Magazine = require("./Magazine.spec"),
	Melee = require("./Melee.spec"),
	NpcLogic = require("./NpcLogic.spec"),
	Perception = require("./Perception.spec"),
	Projectile = require("./Projectile.spec"),
	RateLimiter = require("./RateLimiter.spec"),
	Recoil = require("./Recoil.spec"),
	SearchState = require("./SearchState.spec"),
	SoundBank = require("./SoundBank.spec"),
	Stance = require("./Stance.spec"),
	Trading = require("./Trading.spec"),
	UseAnim = require("./UseAnim.spec"),
	Validate = require("./Validate.spec"),
	WeaponAnim = require("./WeaponAnim.spec"),
	WeaponArt = require("./WeaponArt.spec"),
	WeaponCondition = require("./WeaponCondition.spec"),
	WeaponHold = require("./WeaponHold.spec"),
	WeaponMods = require("./WeaponMods.spec"),
	Weapons = require("./Weapons.spec"),
	Weight = require("./Weight.spec"),
}

local passed, failed = 0, 0
for specName, tests in specs do
	for _, test in tests do
		local ok, err = pcall(test.run)
		if ok then
			passed += 1
			print(`  ok    {specName}: {test.name}`)
		else
			failed += 1
			print(`  FAIL  {specName}: {test.name}\n        {err}`)
		end
	end
end

print(`\n{passed} passed, {failed} failed`)
process.exit(if failed > 0 then 1 else 0)
