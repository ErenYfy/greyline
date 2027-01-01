--!strict
-- The player's own hands while they use medicine, food or drink, or set
-- something down for a quest. The arms trail behind a turn and bob with the
-- steps like the gun does, and every sound starts when the hand gets there.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Arms = require("../Arms")
local GunController = require("../GunController")
local HandSounds = require(ReplicatedStorage.Shared.HandSounds)
local ItemView = require("../ItemView")
local Sfx = require("../Sfx")
local Sounds = require(ReplicatedStorage.Shared.Sounds)
local UsePose = require(ReplicatedStorage.Shared.View.UsePose)
local Using = require(ReplicatedStorage.Shared.Health.Using)
local Zones = require(ReplicatedStorage.Shared.Health.Zones)

local Treating = {}

type Given = { id: string, view: ItemView.ItemView }
type Hand = {
	view: ItemView.ItemView,
	use: Using.Use,
	zone: Zones.Zone?, -- where the wound is
	shape: UsePose.Shape,
	since: number,
	takes: number,
	quiet: () -> (),
	beats: { UsePose.Beat }, -- still to be heard, the next one first
	given: { Given }, -- what comes out of a bag, made when it starts
	long: boolean, -- one recording for all of it
}

local LOUD = 0.6
local FAR = 60
local AWAY = CFrame.new(0, -5000, 0)

local hand: Hand? = nil
local arms = Arms.new()

-- With the sounds of every single move there's one for each beat. Until they are
-- uploaded the one long recording has to do.
local function whole(beats: { UsePose.Beat }): boolean
	for _, beat in beats do
		if beat.sound and #Sounds.takes(`hands/{beat.sound}`) == 0 then
			return true
		end
	end
	return false
end

local function hear(takes: { string }): () -> ()
	return Sfx.at(takes, workspace.CurrentCamera.CFrame.Position, LOUD, FAR)
end

function Treating.stop()
	if hand then
		hand.quiet()
		hand.view:destroy()
		for _, given in hand.given do
			given.view:destroy()
		end
		hand = nil
		GunController.stow("health", false)
	end
end

-- `placed` things are set down instead of used up. `zone` is what gets treated.
function Treating.begin(id: string, takes: number, placed: boolean?, zone: Zones.Zone?)
	Treating.stop()
	local use = Using.get(id, placed)
	local view = ItemView.held(id, nil, Using.size(id))
	local shape = view:shape()
	local beats = UsePose.beats(use, takes, shape)
	local long = whole(beats)
	local given: { Given } = {}
	for _, other in use.gives or {} do
		table.insert(given, { id = other, view = ItemView.world(other, Using.size(other)) })
	end
	hand = {
		view = view,
		use = use,
		zone = zone,
		shape = shape,
		since = os.clock(),
		takes = takes,
		quiet = if long then hear((HandSounds :: any)[use.sound]) else function() end,
		beats = if long then {} else beats,
		given = given,
		long = long,
	}
	arms:start()
	GunController.stow("health", true)
end

-- What came out of the bag, by the one mesh of it that matters.
local function give(now: Hand, given: { which: number, at: CFrame }?, world: CFrame)
	for i, thing in now.given do
		local at = AWAY
		if given and given.which == i then
			local shape, core = thing.view:shape(), Using.core(thing.id)
			local piece = if core then shape.pieces[core] else nil
			if core and piece then
				for name in shape.pieces do
					if name ~= core then
						thing.view:hide(name)
					end
				end
			end
			local middle = if piece then piece.middle else Vector3.new(0, shape.size.Y / 2, 0)
			at = world * given.at * CFrame.new(-middle)
		end
		thing.view:place(at)
	end
end

local EARLY = 0.22 -- seconds before the end the gun starts to come up, past the sinking hands

local function step(dt: number)
	local now, camera = hand, workspace.CurrentCamera
	if camera == nil then
		return
	elseif now == nil then
		arms:rest(camera, dt)
		return
	end
	local at = os.clock() - now.since
	if at >= now.takes - EARLY then
		GunController.stow("health", false)
	end
	while now.beats[1] and at >= now.beats[1].at do
		local beat = table.remove(now.beats, 1) :: UsePose.Beat
		if beat.sound then
			hear(Sounds.takes(`hands/{beat.sound}`))
		end
	end
	if next(now.shape.pieces) == nil then
		now.shape = now.view:shape() -- its model came late
		if next(now.shape.pieces) == nil then
			return
		end
		now.beats = if now.long then {} else UsePose.beats(now.use, now.takes, now.shape)
		while now.beats[1] and at >= now.beats[1].at do
			table.remove(now.beats, 1) -- too late for these
		end
	end
	local pose = UsePose.solve(now.use, at, now.takes, now.shape, now.zone)
	local world = arms:step(camera, dt, pose.head, pose.kneel)
	now.view:use(pose, world)
	give(now, pose.given, world)
end

function Treating.start()
	Sfx.ready(Sounds.under("hands/"))
	RunService:BindToRenderStep("Treating", Enum.RenderPriority.Camera.Value + 2, step)
end

return Treating
