--!strict
-- The full list of network endpoints. The server creates exactly these, so a
-- client can never invent a new one. Pure module.
--
-- toClient: server -> client events. toServer: client -> server events
-- (fire-and-forget, rate-limited). functions: client asks, server answers.
-- The server never invokes a client (that would let a client stall the server).

return table.freeze({
	toClient = table.freeze({
		"InventoryUpdated", -- (view) the player's own containers
		"ContainerOpened", -- (id, title, grid) a crate or body the player is searching
		"ContainerClosed", -- (id)
		"Notify", -- (text)
		"RaidInfo", -- (info) extracts, end time
		"ExtractProgress", -- (name?, fraction?) nil name = left the zone
		"RaidResult", -- (result) "extracted" | "killed" | "mia"
		"WeaponState", -- (state) equipped slot, rounds loaded, reloading
		"ShotFired", -- (shot: ShotInfo) a round left a muzzle: clients simulate the tracer and play the gunshot
		"BulletImpact", -- (position, normal, materialName, hitCharacter: boolean) where a round landed
		"HealthState", -- (snapshot) per-limb health, effects, energy, hydration (see Health.snapshot)
		"DamageTaken", -- (part, fromPosition?) for the hit direction indicator and flinch
		"ActionProgress", -- (label?, seconds?) a timed action started (nil label = ended or cancelled)
		"SearchProgress", -- (containerId, revealedCount, totalCount) items revealed while searching
		"Movement", -- (state) server-decided walk speed, sprint allowed, weight, stamina caps
	}),
	toServer = table.freeze({
		"Fire", -- (origin, direction)
		"Reload", -- ()
		"Equip", -- (slot) "primary" | "primary2" | "holster" | "melee" | "none"
		"MeleeSwing", -- (eyePosition, lookDirection) the drawn melee weapon lands a swing
		"CloseContainer", -- ()
		"CancelAction", -- () stop the current timed action (healing, loading a mag)
		"UseQuickSlot", -- (key) use whatever is bound to quick slot "4".."9"
		"Sprinting", -- (isSprinting) client intent; the server decides stamina and speed
		"SetFireMode", -- (mode) one of the equipped weapon's fire modes
		"FixMalfunction", -- () clear a misfeed or jam (timed)
		"Stance", -- (stance, lean) wanted stance and lean (-1 left, 0, 1 right); the server decides
	}),
	functions = table.freeze({
		"GetInventory", -- () -> view
		"MoveItem", -- (uid, fromId, toId, x?, y?, rotated?) -> ok
		"QuickMove", -- (uid, fromId) -> (ok, reason?)
		"Deploy", -- () -> (ok, message?)
		"ReturnToHideout", -- () -> ok
		"UseItem", -- (uid, part?) -> (ok, message?) meds on a body part, food, drink
		"LoadMag", -- (ammoUid, magUid) -> (ok, message?) loads round by round over time
		"UnloadMag", -- (magUid) -> (ok, message?) unloads round by round into free space
		"SetQuickSlot", -- (key, uid?) -> ok bind or clear quick slot "4".."9"
		"CheckWeapon", -- () -> info about the equipped weapon's mag (approximate) and chamber
		"AttachMod", -- (modUid, fromId, weaponUid, path) -> (ok, message?) mount a part from a grid at slot path "handguard/rail_top"
		"DetachMod", -- (weaponUid, path, toId, x?, y?, rotated?) -> (ok, message?) take the part at path (with its subtree) off into a grid
		"AttachGearPart", -- (partUid, fromId, shellUid, slot?) -> (ok, message?) fit a helmet part or pouch on a worn or stashed shell ("" / nil slot = first free)
		"DetachGearPart", -- (shellUid, slot, toId, x?, y?, rotated?) -> (ok, message?) take a fitted gear part off into a grid
		"ToggleGearPart", -- (shellUid, slot) -> (ok, message?) NVG up/down, helmet light or strobe on/off
		"BuyMod", -- (traderId, itemId, weaponUid, path) -> (ok, message?) hideout: buy a part and mount it at path; the part it replaces goes to the stash
		"GetTraders", -- () -> Trading.View (hideout) levels, stock and prices
		"TraderBuy", -- (traderId, itemId, count) -> (ok, message?, view?) bought items go to the stash
		"TraderSell", -- (traderId, uid) -> (ok, message?, view?) sells a stash item for Marks
	}),
})
