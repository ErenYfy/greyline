--!strict
-- The notes the private test place takes by itself, as plain lines of text: what
-- went wrong, how fast it ran, who died where. Only while Workspace has the
-- attribute TestNotes; the project files of the real game never set it
-- (tests/notes.spec looks).
--
-- Nobody's name or number is ever in them. The game's owner is "owner", others
-- are "friend 1", "friend 2" in the order they came in.
local Notes = {}

-- The attribute on Workspace, and the data store the lines are kept in.
Notes.SWITCH = "TestNotes"
Notes.STORE = "TestNotes_1"

Notes.LONGEST = 180 -- letters a client may send in one line; server/Guard stops at 200
Notes.BATCH = 20 -- lines in one message of a client
Notes.LINES = 3000 -- that one server keeps
local TEXT = 1000 -- letters of a line; a soldier's whole gear fits

-- What a line can be about. A client may only send those marked true.
local KINDS: { [string]: boolean } = {
	error = true,
	warning = true,
	missing = true, -- a picture, sound or shape that didn't load
	speed = true, -- frames a second and memory
	waiting = true, -- how long something took
	wrong = true, -- the key for "something is wrong here"
	screen = true,
	trip = false, -- between the two places
	raid = false, -- in, out, dead
	server = false,
}
-- The same thing again only counts up.
local SAME: { [string]: boolean } = { error = true, warning = true, missing = true }

export type Line = { at: number, who: string, kind: string, text: string, times: number, last: number }
export type Book = { lines: { Line }, same: { [string]: Line }, lost: number, changed: boolean }

function Notes.new(): Book
	return { lines = {}, same = {}, lost = 0, changed = false }
end

-- Plain letters only: a data store refuses anything that isn't proper text.
local function plain(text: string, longest: number): string
	local line = string.gsub(string.gsub(text, "%s+", " "), "[^\32-\126]", "?")
	return if #line > longest then `{string.sub(line, 1, longest - 4)} ...` else line
end

-- `names`: what has to go, and what to write instead.
function Notes.clean(text: string, names: { [string]: string }): string
	local order: { string } = {}
	for name in names do
		if #name > 0 then
			table.insert(order, name)
		end
	end
	-- "Anna" must not eat the beginning of "Anna_2012".
	table.sort(order, function(a: string, b: string)
		return #a > #b
	end)
	-- First marks, then what they stand for: a new word must not be taken for a name.
	for i, name in order do
		local find = string.gsub(name, "%p", "%%%0")
		-- Short ones and plain numbers only when they stand alone.
		if #name <= 3 or string.match(name, "^%d+$") then
			find = `%f[%w]{find}%f[%W]`
		end
		text = string.gsub(text, find, `\1{string.rep("\2", i)}\3`)
	end
	text = string.gsub(text, "\1(\2+)\3", function(mark)
		return names[order[#mark]]
	end)
	-- Somebody who was never on this server. Our pictures and sounds have longer numbers.
	return (
		string.gsub(text, "%d+", function(number)
			return if #number >= 7 and #number <= 11 then "(a number)" else number
		end)
	)
end

function Notes.add(book: Book, at: number, who: string, kind: string, text: string)
	text = plain(text, TEXT)
	local key = `{who}|{kind}|{text}`
	local old = if SAME[kind] then book.same[key] else nil
	book.changed = true
	if old then
		old.times += 1
		old.last = at
		return
	elseif #book.lines >= Notes.LINES then
		book.lost += 1
		return
	end
	local line = { at = at, who = who, kind = kind, text = text, times = 1, last = at }
	table.insert(book.lines, line)
	if SAME[kind] then
		book.same[key] = line
	end
end

-- What a client sent: a list of { kind, text }. Anything odd is left out.
function Notes.take(sent: unknown): { { kind: string, text: string } }
	local good = {}
	if type(sent) == "table" then
		for i = 1, Notes.BATCH do
			local one = (sent :: any)[i]
			if type(one) == "table" and type(one[1]) == "string" and type(one[2]) == "string" then
				if KINDS[one[1]] and #one[2] <= Notes.LONGEST then
					table.insert(good, { kind = one[1], text = one[2] })
				end
			end
		end
	end
	return good
end

-- What a client may send in one line.
function Notes.short(text: string): string
	return plain(text, Notes.LONGEST)
end

local function clock(at: number): string
	return os.date("!%H:%M:%S", at) :: string
end

-- "18:42:07 | friend 1 | error | attempt to index nil | 12 times, last 18:44:10"
function Notes.line(line: Line): string
	local again = if line.times > 1 then ` | {line.times} times, last {clock(line.last)}` else ""
	return `{clock(line.at)} | {line.who} | {line.kind} | {line.text}{again}`
end

-- How the last minute ran, from how long each frame took (seconds).
-- "58 frames a second, slowest hundredth 31, 2 stutters, longest 0.21 s"
function Notes.speed(frames: { number }): string?
	if #frames == 0 then
		return nil
	end
	local sorted, all, stutters = table.clone(frames), 0, 0
	table.sort(sorted)
	for _, frame in frames do
		all += frame
		stutters += if frame > 0.1 then 1 else 0
	end
	local slow = sorted[math.max(1, math.ceil(#sorted * 0.99))]
	return string.format(
		"%.0f frames a second, slowest hundredth %.0f, %d stutters, longest %.2f s",
		#frames / math.max(all, 1e-6),
		1 / math.max(slow, 1e-6),
		stutters,
		sorted[#sorted]
	)
end

return Notes
