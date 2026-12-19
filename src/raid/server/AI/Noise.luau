--!strict
-- Sound event bus for the AI. Gunshots, footsteps, landings, reloads and NPC
-- voices are emitted here; Senses listens and works out which NPCs hear them
-- (distance and occlusion via Perception). Nothing is sent to clients.

export type Event = {
	position: Vector3,
	kind: string, -- a Perception.LOUDNESS key
	source: Instance?, -- the character or NPC model that made the sound
	team: string?, -- NPC faction, nil for players
	time: number, -- os.clock()
}

export type Listener = (event: Event) -> ()

local Noise = {}

local listeners: { Listener } = {}

function Noise.emit(position: Vector3, kind: string, source: Instance?, team: string?)
	if #listeners == 0 then
		return
	end
	local event: Event = { position = position, kind = kind, source = source, team = team, time = os.clock() }
	for _, listener in listeners do
		local ok, err = pcall(listener, event)
		if not ok then
			warn(`[Noise] listener failed: {err}`)
		end
	end
end

-- Returns a function that removes the listener.
function Noise.listen(callback: Listener): () -> ()
	table.insert(listeners, callback)
	return function()
		local index = table.find(listeners, callback)
		if index ~= nil then
			table.remove(listeners, index)
		end
	end
end

return Noise
