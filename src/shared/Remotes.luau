--!strict
-- The full list of network endpoints. The server creates exactly these, so a
-- client can never invent a new one. Pure module.
--
-- Events: fire-and-forget. Functions: client asks, server answers.
-- The server never invokes a client (that would let a client stall the server).

return table.freeze({
	events = table.freeze({
		-- server -> client
		"ProfileUpdated",
		"Notify",
	}),
	functions = table.freeze({
		-- client -> server
		"GetProfile",
		"MoveStashItem",
	}),
})
