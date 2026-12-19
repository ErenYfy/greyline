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
		"ShotFired", -- (shooterUserId, origin, hitPosition, hitCharacter) for tracers
	}),
	toServer = table.freeze({
		"Fire", -- (origin, direction)
		"Reload", -- ()
		"Equip", -- (slot)
		"CloseContainer", -- ()
	}),
	functions = table.freeze({
		"GetInventory", -- () -> view
		"MoveItem", -- (uid, fromId, toId, x?, y?, rotated?) -> ok
		"QuickMove", -- (uid, fromId) -> ok
		"Deploy", -- () -> (ok, message?)
		"ReturnToHideout", -- () -> ok
	}),
})
