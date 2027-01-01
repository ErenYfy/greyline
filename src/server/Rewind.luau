--!strict
-- Remembers for half a second how every body stood, and looks up what a player
-- saw when they fired (Shared/Guns/Rewind).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Past = require(ReplicatedStorage.Shared.Guns.Rewind)
local Validate = require(ReplicatedStorage.Shared.Core.Validate)

type Body = {
	model: Model,
	root: BasePart,
	parts: { BasePart },
	sizes: { Vector3 },
	track: Past.Track,
	drawn: { CFrame }, -- its parts from the root, on the way to the pose they are set to
	prone: boolean,
	turnedAt: number, -- when they last went down or got up
}

-- What a line met: the same as Roblox's own, so whoever is told needs to know nothing.
export type Hit = {
	Instance: BasePart,
	Position: Vector3,
	Normal: Vector3,
	Material: Enum.Material,
	Distance: number,
}

local Rewind = { FAIR = Past.FAIR }

local FURTHEST = 1e6 -- studs
local LIMBS = 6 -- studs a part can be from the middle of its body
local LEARNS = 0.3 -- of each new look at how late somebody sees the others

-- How quickly the others' screens draw a new pose (View/BodyMotion), per second. Here
-- a body goes there at once, so without this nobody could hit a head that is just
-- coming out from behind a corner.
local BENDS, LIES, LYING = 11, 5, 0.6

local bodies: { [Model]: Body } = {}
local usual: { [Player]: number } = {} -- seconds, from the shots where it was plain

-- Call once for every body that can be shot, with all its parts there.
function Rewind.add(model: Model)
	local root = model:FindFirstChild("HumanoidRootPart")
	if root == nil or not root:IsA("BasePart") then
		return
	end
	local body: Body = {
		model = model,
		root = root,
		parts = {},
		sizes = {},
		track = Past.new(),
		drawn = {},
		prone = model:GetAttribute("Prone") == true,
		turnedAt = -10,
	}
	for _, part in model:GetChildren() do
		if part:IsA("BasePart") and part ~= root and part.Name ~= "HeldGun" then
			table.insert(body.parts, part)
			table.insert(body.sizes, part.Size)
		end
	end
	bodies[model] = body
end

function Rewind.forget(model: Model)
	bodies[model] = nil
end

-- Everybody in it, for lines that shall only meet the rest of the world.
function Rewind.bodies(): { Instance }
	local list: { Instance } = {}
	for model in bodies do
		table.insert(list, model)
	end
	return list
end

-- How late they usually see the others and how late they can at most, by what
-- Roblox says about their connection; in Studio that is nothing.
local function likely(player: Player): (number, number)
	local ping = player:GetNetworkPing() + Past.DRAWN
	local most = math.min(ping + Past.SLACK, Past.MOST)
	return math.min(usual[player] or ping, most), most
end

-- For the first test with real people: how late they really see each other. Only
-- while Workspace has the attribute LogRewind; one line for each player and minute.
local MINUTE = 60
local noted: { [Player]: { since: number, shots: number, late: { number } } } = {}
local function note(player: Player, back: number?)
	if workspace:GetAttribute("LogRewind") ~= true then
		return
	end
	local now = os.clock()
	local list = noted[player] or { since = now, shots = 0, late = {} }
	noted[player] = list
	list.shots += 1
	if back then
		table.insert(list.late, back)
	end
	if now - list.since < MINUTE then
		return
	end
	noted[player] = nil
	local late, ping = list.late, player:GetNetworkPing()
	table.sort(late)
	local function share(at: number): number
		return late[math.max(1, math.ceil(#late * at))] or 0
	end
	print(
		string.format(
			"GLFEEL looked back: %d shots, %d at somebody moving, half %.3f s, nine in ten %.3f s, ping %.3f s, of it drawing %.3f s",
			list.shots,
			#late,
			share(0.5),
			share(0.9),
			ping,
			share(0.5) - ping
		)
	)
end

-- How many seconds ago they saw what they shot at. `model` and `seen` are who that
-- was and where their screen drew the root part.
function Rewind.back(player: Player, model: unknown, seen: unknown): number
	local guess, most = likely(player)
	local body = if model ~= nil then bodies[model :: any] else nil
	if body == nil or not Validate.position(seen, body.root.Position, FURTHEST) then
		return guess
	end
	local back = Past.back(body.track, os.clock(), seen :: Vector3, guess, most)
	if back == nil then
		return guess
	end
	-- Only somebody on the move shows how late the picture was.
	if body.root.AssemblyLinearVelocity.Magnitude > 5 then
		usual[player] = guess + (back - guess) * LEARNS
		note(player, back)
	else
		note(player, nil)
	end
	return back
end

-- The same for a shot that had to wait here for `waited` seconds more.
function Rewind.later(back: number, waited: number): number
	return math.min(back + waited, math.max(back, Past.MOST))
end

local function blocked(from: Vector3, to: Vector3, params: RaycastParams): boolean
	return workspace:Raycast(from, to - from, params) ~= nil
end

-- Whether they could still have fired from there a moment ago: for shots that
-- waited here longer than is fair, once their shooter is behind something.
function Rewind.hidden(character: Model, start: Vector3): boolean
	local head = character:FindFirstChild("Head")
	if head == nil or not head:IsA("BasePart") then
		return true
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = Rewind.bodies()
	return blocked(head.Position, start, params)
end

-- The first thing on this line, with the bodies as they stood `back` seconds ago.
-- `params` has to leave out all of Rewind.bodies(), `eye` is where the shot came
-- from. The place it returns is on the body as it stands now.
function Rewind.cast(
	by: Model,
	eye: Vector3,
	from: Vector3,
	move: Vector3,
	back: number,
	params: RaycastParams
): Hit?
	local world = workspace:Raycast(from, move, params)
	local at = os.clock() - back
	local far = if world then (world.Position - from).Magnitude / math.max(move.Magnitude, 1e-6) else 1
	local met: Past.Box? = nil
	local who: Body? = nil
	for model, body in bodies do
		-- Who is gone stays on the list until the next look at everybody.
		local there = model ~= by and model.Parent ~= nil
		local box = if there then Past.meets(body.track, at, body.sizes, from, move) else nil
		if box and box.t <= far then
			-- Whoever got behind something can't be reached far into the past.
			if back > Past.FAIR and blocked(eye, body.parts[box.part].Position, params) then
				local late = Past.part(body.track, os.clock() - Past.FAIR, box.part)
				if late and blocked(eye, late, params) then
					continue
				end
			end
			met, who, far = box, body, box.t
		end
	end
	if met == nil or who == nil then
		return world :: any
	end
	local part = (who :: Body).parts[met.part]
	local inside = met.place:PointToObjectSpace(from + move * met.t)
	return {
		Instance = part,
		Position = part.CFrame:PointToWorldSpace(inside),
		Normal = part.CFrame:VectorToWorldSpace(met.place:VectorToObjectSpace(met.normal)),
		Material = part.Material,
		Distance = move.Magnitude * met.t,
	}
end

function Rewind.start()
	local waited = 0
	RunService.Heartbeat:Connect(function(dt)
		waited += dt
		if waited < Past.EVERY - 0.002 then
			return
		end
		local long = waited
		waited = 0
		local now = os.clock()
		for model, body in bodies do
			if model.Parent == nil then
				bodies[model] = nil
				continue
			end
			local prone = model:GetAttribute("Prone") == true
			if prone ~= body.prone then
				body.prone, body.turnedAt = prone, now
			end
			local quick = if now - body.turnedAt < LYING then LIES else BENDS
			local share, root = 1 - math.exp(-long * quick), body.root.CFrame
			local parts = {}
			for i, part in body.parts do
				local to = root:ToObjectSpace(part.CFrame)
				local was = body.drawn[i]
				if not (to.Position.Magnitude <= LIMBS) then
					to = was or CFrame.identity -- no limb comes off, whatever a client says
				end
				local at: CFrame = if was then was:Lerp(to, share) else to
				body.drawn[i], parts[i] = at, root * at
			end
			Past.add(body.track, { at = now, root = body.root.Position, parts = parts })
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		usual[player], noted[player] = nil, nil
	end)
end

return Rewind
