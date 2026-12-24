--!strict
-- Roblox's data stores the way they are on a bad day: every call takes a while,
-- some fail, some save and still report an error, and changes run again when
-- another server was quicker. With it the servers use the real ProfileStore.
local arena = require("./arena")
local serde = require("@lune/serde")

local cloud = {}

export type Cloud = {
	random: () -> number,
	raw: { [string]: { [string]: string } }, -- what is really stored, by store and key
	topics: { [string]: { [any]: (message: any) -> () } },
	fails: number, -- share of the calls that do nothing and fail
	lies: number, -- share that save and fail then
	slow: number, -- seconds a call takes at most
	down: boolean, -- nothing works
	calls: number,
}

function cloud.new(seed: number): Cloud
	return {
		random = arena.random(seed),
		raw = {},
		topics = {},
		fails = 0,
		lies = 0,
		slow = 0.4,
		down = false,
		calls = 0,
	}
end

-- What is stored, as a table of its own.
function cloud.read(self: Cloud, store: string, key: string): any
	local text = self.raw[store] and self.raw[store][key]
	return if text then serde.decode("json", text) else nil
end

-- JSON turns numbers that are whole into others for nobody, but it has no NaN
-- and no tables with both lists and names.
local function encode(value: any): string
	local function look(what: any, where: string)
		local kind = type(what)
		if kind == "table" then
			local list = #what > 0
			for key, inner in what do
				assert(type(key) == (if list then "number" else "string"), `mixed keys at {where}.{key}`)
				look(inner, `{where}.{key}`)
			end
		else
			assert(kind == "string" or kind == "number" or kind == "boolean", `{kind} at {where}`)
			assert(what == what and what ~= math.huge and what ~= -math.huge, `{what} at {where}`)
		end
	end
	look(value, "")
	return serde.encode("json", value)
end

local INFO = {
	GetMetadata = function()
		return {}
	end,
	GetUserIds = function()
		return {}
	end,
}

-- The services one server sees. `task` is its clock.
function cloud.services(self: Cloud, task: any): (any, any)
	local function wait()
		self.calls += 1
		task.wait(self.random() * self.slow / 2)
	end
	local function check(share: number)
		if self.down or self.random() < share then
			error("502: API Services rejected request", 0)
		end
	end
	local stores = {
		GetDataStore = function(_, name: string)
			self.raw[name] = self.raw[name] or {}
			local all = self.raw[name]
			local store: any = {}
			function store.GetAsync(_, key: string)
				wait()
				check(self.fails)
				return cloud.read(self, name, key), INFO
			end
			function store.UpdateAsync(_, key: string, change: (old: any) -> any)
				wait()
				check(self.fails)
				local from = all[key]
				local new = change(cloud.read(self, name, key))
				if new == nil then
					return nil
				end
				local text = encode(new)
				assert(#text < 4_000_000, "too big for the store")
				wait()
				while all[key] ~= from do -- somebody was quicker
					from = all[key]
					text = encode(change(cloud.read(self, name, key)))
				end
				check(0)
				all[key] = text
				wait()
				check(self.lies)
				return serde.decode("json", text), INFO
			end
			return store
		end,
	}
	local messaging = {
		SubscribeAsync = function(_, topic: string, heard: (message: any) -> ())
			wait()
			local ears = self.topics[topic] or {}
			self.topics[topic] = ears
			local ear = {}
			ears[ear] = heard
			return {
				Disconnect = function()
					ears[ear] = nil
				end,
			}
		end,
		PublishAsync = function(_, topic: string, data: any)
			wait()
			if self.down or self.random() < self.fails then
				return -- a thread of its own fails there, which only gets logged
			end
			for _, heard in table.clone(self.topics[topic] or {}) do
				task.spawn(heard, { Data = data })
			end
		end,
	}
	return stores, messaging
end

return cloud
