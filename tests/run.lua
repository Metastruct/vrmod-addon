--[[ Offline tests for VRMod. Plain LuaJIT, no Garry's Mod.

	luajit tests/run.lua [addon path] [options]

	--baseline         the path is the original addon: known failures are expected
	--reference PATH   also run the golden scenarios on PATH and compare the numbers
	--filter TEXT      only tests whose name contains TEXT
	--part I/N         only every Nth test, starting at I, to run parts at the same time
	--reverse-hooks    run hooks in the opposite order (GMod's order is undefined)
	--trace, --verbose stack traces in errors; print what the addon prints

	The addon path defaults to the directory above this file. Exit code 0 = as expected.
	The benchmark is separate: luajit tests/bench.lua [addon path] [addon path 2]
]]
jit.off() -- many short-lived worlds: the interpreter is about four times faster here
local here = arg[0]:match("^(.*)/[^/]*$") or "."
package.path = here .. "/lib/?.lua;" .. here .. "/?.lua;" .. package.path
local H = require("harness")

local path, baseline, reference, filter
local part, parts = 1, 1
local i = 1
while arg[i] do
	local a = arg[i]
	if a == "--baseline" then baseline = true
	elseif a == "--reference" then i = i + 1 reference = arg[i]
	elseif a == "--filter" then i = i + 1 filter = arg[i]
	elseif a == "--part" then i = i + 1 part, parts = arg[i]:match("^(%d+)/(%d+)$") part, parts = tonumber(part), tonumber(parts)
	elseif a == "--reverse-hooks" then H.reverseHooks = true
	elseif a == "--trace" then H.trace = true
	elseif a == "--verbose" then H.verbose = true
	else path = a end
	i = i + 1
end
path = (path or here .. "/.."):gsub("/$", "")

for _, f in ipairs { "basic", "tracking", "body", "pickup", "identity", "compat", "regress", "face", "menu", "bugs" } do require("cases." .. f) end

local index = 0
local function selected(name)
	if filter and not name:find(filter, 1, true) then return false end
	index = index + 1
	return index % parts == part % parts
end

local count, bad, notes = {}, 0, {}
local function report(status, name, why)
	count[status] = (count[status] or 0) + 1
	print(("%-6s %s"):format(status, name))
	if why then print("       " .. tostring(why):gsub("\n", "\n       ")) end
end
local t0 = os.clock()
for _, t in ipairs(H.tests) do
	if selected(t.name) then
		local ctx = H.context(path)
		local pass, err = xpcall(function() t.fn(ctx) ctx:noErrors() end, function(e) return H.trace and debug.traceback(e, 2) or tostring(e) end)
		if not pass then -- a Lua error in the addon usually explains a failed assertion
			local clean, first = pcall(ctx.noErrors, ctx)
			if not clean and not tostring(err):find("Lua error", 1, true) then err = err .. "\n" .. tostring(first) end
		end
		local why = t.opt.baseline
		if baseline and why then
			if pass then bad = bad + 1 report("XPASS", t.name, "expected to fail on the original: " .. why)
			else report("XFAIL", t.name, "known: " .. why .. "\nseen:  " .. err) end
		elseif pass then report(why and t.opt.optional and "FIXED" or "pass", t.name)
		elseif t.opt.optional then report("KNOWN", t.name, "existing bug, not required: " .. why .. "\nseen:  " .. err)
		else bad = bad + 1 report("FAIL", t.name, err) end
	end
end
if reference then
	local golden = require("golden")
	for _, s in ipairs(golden.scenarios) do
		if selected("golden: " .. s.name) then
			local ok, err, info = golden.compare(s, reference:gsub("/$", ""), path)
			if ok then report("pass", "golden: " .. s.name, info) else bad = bad + 1 report("FAIL", "golden: " .. s.name, err) end
		end
	end
end
local s = {}
for k, v in pairs(count) do s[#s + 1] = v .. " " .. k end
table.sort(s)
print(("\n%s\n%s  (%.1f s)"):format(path, table.concat(s, ", "), os.clock() - t0))

os.exit(bad == 0 and 0 or 1)
