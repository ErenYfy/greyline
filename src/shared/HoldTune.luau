--!strict
-- Studio-only live tuning for first-person holds (Config.Debug.HoldTune).
-- Hold numbers can be changed while a play test runs, without restarting it:
-- the server reads a line of `key=value;key=value` text (HoldTuneServer) and
-- puts it on ReplicatedStorage; every reader asks here for a value and gets
-- its own default back when the key isn't set. `version` goes up on each
-- change so the viewmodel can rebuild.
--
-- Values: one number (`ARM_W=0.3`), a list (`SHOULDER_L=0.02,-2.4,-1.15`) or
-- a word (`gun=p9c_ember`). Does nothing outside Studio or with the flag off.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(script.Parent.Config)

local HoldTune = {}

HoldTune.ATTRIBUTE = "HoldTune"
HoldTune.enabled = Config.Debug.HoldTune == true and RunService:IsStudio()
HoldTune.version = 0

local numbers: { [string]: { number } } = {}
local words: { [string]: string } = {}

function HoldTune.parse(text: string): ({ [string]: { number } }, { [string]: string })
	local n: { [string]: { number } } = {}
	local w: { [string]: string } = {}
	for entry in string.gmatch(text, "[^;\n]+") do
		local key, value = string.match(entry, "^%s*([%w_%.]+)%s*=%s*(.-)%s*$")
		if key ~= nil and value ~= nil and value ~= "" then
			local list: { number } = {}
			local allNumbers = true
			for item in string.gmatch(value, "[^,]+") do
				local parsed = tonumber(item)
				if parsed == nil then
					allNumbers = false
					break
				end
				table.insert(list, parsed)
			end
			if allNumbers and #list > 0 then
				n[key] = list
			else
				w[key] = value
			end
		end
	end
	return n, w
end

function HoldTune.set(text: string)
	numbers, words = HoldTune.parse(text)
	HoldTune.version += 1
end

function HoldTune.number(key: string, default: number): number
	local list = numbers[key]
	return if list ~= nil then list[1] else default
end

function HoldTune.vector(key: string, default: Vector3): Vector3
	local list = numbers[key]
	if list ~= nil and #list >= 3 then
		return Vector3.new(list[1], list[2], list[3])
	end
	return default
end

function HoldTune.list(key: string): { number }?
	return numbers[key]
end

function HoldTune.word(key: string): string?
	return words[key]
end

if HoldTune.enabled then
	local function read()
		local text = ReplicatedStorage:GetAttribute(HoldTune.ATTRIBUTE)
		HoldTune.set(if typeof(text) == "string" then text else "")
	end
	ReplicatedStorage:GetAttributeChangedSignal(HoldTune.ATTRIBUTE):Connect(read)
	read()
end

return HoldTune
