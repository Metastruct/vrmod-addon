--[[ MOCK BENCHMARK. It does not predict FPS in Garry's Mod.

	luajit tests/bench.lua [addon path] [second addon path]

	32 players, 8 of them in VR. One of the VR players is a real mock client and is the
	viewer; the others replay captured tracking messages. The engine, renderer, bone set-up
	and entity methods are Lua stand-ins, so only call counts and the difference between two
	trees mean anything, and the share of a real frame is unknown.
]]
local ffi = require("ffi")
local now -- microseconds
if jit.os == "Windows" then
	ffi.cdef [[ int QueryPerformanceCounter(int64_t *); int QueryPerformanceFrequency(int64_t *); ]]
	local t = ffi.new("int64_t[1]")
	ffi.C.QueryPerformanceFrequency(t)
	local perMicrosecond = tonumber(t[0]) / 1e6
	function now() ffi.C.QueryPerformanceCounter(t) return tonumber(t[0]) / perMicrosecond end
else
	ffi.cdef [[ typedef struct { long s; long ns; } vrmod_ts; int clock_gettime(int, vrmod_ts *); ]]
	local ts = ffi.new("vrmod_ts")
	function now() ffi.C.clock_gettime(1, ts) return tonumber(ts.s) * 1e6 + tonumber(ts.ns) / 1e3 end
end

local here = arg[0]:match("^(.*)/[^/]*$") or "."
package.path = here .. "/lib/?.lua;" .. here .. "/?.lua;" .. package.path

if arg[1] ~= "--raw" then
	print("MOCK BENCHMARK, 32 players, 8 in VR. Not a prediction of FPS.\n")
	local paths = { arg[1] or here .. "/..", arg[2] }
	local rows, cols = {}, {}
	for i, p in ipairs(paths) do -- separate processes, so one tree's JIT traces cannot affect the other
		local cmd = ('"%s" "%s" --raw "%s"'):format(arg[-1] or "luajit", arg[0], (p:gsub("/$", "")))
		local f = io.popen(jit.os == "Windows" and '"' .. cmd .. '"' or cmd) -- cmd.exe removes the outer quotes
		cols[i] = {}
		for l in f:lines() do
			local k, v = l:match("^(.-)\t(.*)$")
			if k then if i == 1 then rows[#rows + 1] = k end cols[i][k] = v else print(l) end
		end
		f:close()
		print(("[%d] %s"):format(i, p))
	end
	print()
	print(("%-78s %12s %12s"):format("", "[1]", paths[2] and "[2]" or ""))
	for _, k in ipairs(rows) do print(("%-78s %12s %12s"):format(k, cols[1][k], cols[2] and cols[2][k] or "")) end
	os.exit(0)
end

local H = require("harness")
local V = H.V
local t = H.context(arg[2])
local w = t:world { cheapBones = true }
local a = w:connect("alice")
local fakes = {}
for i = 2, 32 do
	local _, ed = w:connect("player" .. i, { headless = true, pos = V((i % 8) * 60, math.floor(i / 8) * 60, 0) })
	if i <= 8 then fakes[#fakes + 1] = ed end
end
w:step(150)

local function median(q) table.sort(q) return q[math.floor(#q / 2) + 1] end
local FRAMES = 400
local ticks, k = nil, 0
local function measure()
	local client, server = {}, {}
	local hookTime, hookCalls = {}, {}
	local names = { "PreRender", "PrePlayerDraw", "PostPlayerDraw", "CalcMainActivity" }
	local function frame()
		k = k + 1
		w.time, w.frame, w.dt = w.time + 0.015, w.frame + 1, 0.015
		local t0 = now()
		w:serverTick()
		if ticks then for i, ed in ipairs(fakes) do w:replay(ticks[(k + 7 * i) % #ticks + 1], ed) end end
		local t1 = now()
		w:pump()
		w:clientFrame(a)
		local t2 = now()
		w:pump()
		return t1 - t0, t2 - t1
	end
	for _ = 1, 200 do frame() end
	-- counts and garbage
	collectgarbage() collectgarbage("stop")
	local mem = collectgarbage("count")
	local before = { [w.sv] = {}, [a] = {} }
	for r, c in pairs(before) do for n, v in pairs(r.count) do c[n] = v end end
	for _ = 1, 50 do frame() end
	local out = { garbage = (collectgarbage("count") - mem) / 50 }
	for r, c in pairs(before) do for n, v in pairs(r.count) do out[(r == a and "client " or "server ") .. n] = (v - c[n]) / 50 end end
	collectgarbage("restart")
	for i = 1, FRAMES do server[i], client[i] = frame() end
	out.server, out.client = median(server), median(client)
	-- time inside each hook event, measured separately because the timers cost time too
	local hook = a.env.hook
	local call = hook.Call
	hook.Call = function(ev, ...)
		if not hookTime[ev] then return call(ev, ...) end
		local t0 = now()
		local x, y, z = call(ev, ...)
		hookTime[ev] = hookTime[ev] + now() - t0
		return x, y, z
	end
	for _, n in ipairs(names) do hookTime[n] = 0 end
	for _ = 1, 200 do frame() end
	hook.Call = call
	for _, n in ipairs(names) do out[n] = hookTime[n] / 200 end
	return out
end

local idle = measure()
local join, tick = nil, {}
w.onMessage = function(m, r) if r == a then if m.name == "vrutil_net_join" then join = m elseif m.name == "vrutil_net_tick" then tick[#tick + 1] = m end end end
H.startVR(a, H.motion(false, 70, 0)) w:step(80)
w.onMessage = nil
for _, ed in ipairs(fakes) do w:replay(join, ed) end
w:pump()
ticks = tick
local vr = measure()
for _, ed in ipairs(fakes) do H.ok(a.env.vrmod.IsPlayerInVR(a:ent(ed)) and a.env.vrmod.GetHMDPos(a:ent(ed)).z > 40, "a fake VR player is not tracked") end

local function row(k, v) print(k .. "\t" .. v) end
local function f1(x) return ("%.1f"):format(x) end
for _, n in ipairs { "SteamID", "GetBySteamID", "SteamID64", "GetAll" } do
	row("client: " .. n .. "() calls per frame, nobody in VR", f1(idle["client " .. n])) row("client: " .. n .. "() calls per frame, 8 in VR", f1(vr["client " .. n]))
end
row("server: SteamID() calls per tick, 8 in VR", f1(vr["server SteamID"]))
row("client: us per frame, nobody in VR (cost of the mock)", f1(idle.client))
row("client: us per frame, 8 in VR", f1(vr.client))
row("client: us added by VR", f1(vr.client - idle.client))
for _, n in ipairs { "PreRender", "PrePlayerDraw", "PostPlayerDraw", "CalcMainActivity" } do row("  of which hook " .. n .. " (incl. mock)", f1(vr[n])) end
row("server: us per tick, 8 in VR", f1(vr.server))
row("garbage, both realms: KB per frame, 8 in VR", f1(vr.garbage))
-- summed and spread over players, so the JIT cannot drop or hoist the call
local sum = 0
for _, x in ipairs { { "client", a }, { "server", w.sv } } do
	local get, best, list = x[2].env.vrmod.GetHMDPos, math.huge, {}
	for i, ed in ipairs(fakes) do list[i] = x[2]:ent(ed) end
	for _ = 1, 5 do
		local t0 = now()
		for i = 1, 70000 do sum = sum + get(list[i % 7 + 1]).x end
		best = math.min(best, (now() - t0) / 70000 * 1000)
	end
	row(x[1] .. ": ns per vrmod.GetHMDPos(ply) (mock SteamID is far cheaper than the real one)", ("%.0f"):format(best))
end
if sum ~= sum then print("NaN") end
local ok, err = pcall(t.noErrors, t)
if not ok then print("LUA ERRORS, numbers are not valid: " .. err) end
