--!strict
-- The player's own hands while they use medicine, food or drink.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local GunController = require("../GunController")
local HandPose = require(ReplicatedStorage.Shared.View.HandPose)
local HandSounds = require(ReplicatedStorage.Shared.HandSounds)
local ItemView = require("../ItemView")
local Sfx = require("../Sfx")
local Using = require(ReplicatedStorage.Shared.Health.Using)

local Treating = {}

type Hand = { view: ItemView.ItemView, move: string, size: Vector3, since: number, quiet: () -> () }

local hand: Hand? = nil

function Treating.stop()
	if hand then
		hand.quiet()
		hand.view:destroy()
		hand = nil
		GunController.stow("health", false)
	end
end

function Treating.begin(id: string)
	Treating.stop()
	local use = Using.get(id)
	local view = ItemView.held(id)
	hand = {
		view = view,
		move = use.move,
		size = view:size(),
		since = os.clock(),
		quiet = Sfx.at((HandSounds :: any)[use.sound], workspace.CurrentCamera.CFrame.Position, 0.6, 60),
	}
	GunController.stow("health", true)
end

function Treating.start()
	RunService:BindToRenderStep("Treating", Enum.RenderPriority.Camera.Value + 2, function()
		if hand then
			hand.view:show(HandPose.use(hand.move, os.clock() - hand.since, hand.size))
		end
	end)
end

return Treating
