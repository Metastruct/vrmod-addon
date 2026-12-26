--[[

	VRMod state (shared). This file has to load before every other vrmod file, hence the name.

	state.session
		Table with the local session fields: tracking, input, origin, scale, active, view, menuFocus...
		The table itself is never replaced, so files can keep it in a local. Its subtables (tracking, input, view, ...) are replaced
		all the time, don't keep references to those.

	state.players[ply] = entry
		Per player state for everyone who is in vr, keyed by the player entity. An entry exists only while the player is in vr.
		This is what hooks that run often should use: one table lookup, no SteamID() call. Read only outside of this file.
		
		Shared fields:
			player				= Player
			steamid				= String
			characterAltHead	= Bool
			dontHideBullets		= Bool
		Server fields:
			latestFrame			= Table (relative to the player)
			fullBody			= Bool or nil (full body tracking on/off, nil if the player hasn't calibrated since entering vr)
			fullBodyOff			= true or nil (the player has turned it off in the menu)
			latestFrameWorld	= Table (created on demand by the api, no trackers)
			heldItems			= Table (1 = left, 2 = right)
		Client fields:
			frames				= Table (ring buffer of received frames, stays empty for the local player)
			latestFrameIndex	= Int
			lerpedFrame			= Table or nil (worldspace. The table is reused for as long as the entry exists, the vectors and angles in it are not)
			ownFrame			= Table or nil (the table that vrmod reuses for lerpedFrame, tables assigned by other addons are not written to)
			playbackTime		= Float (playhead position in frame timestamp space)
			sysTime				= Float (used to determine dt from previous lerp for advancing playhead position)
			buffering			= Bool
			debugState, debugTickCount, debugTps, debugTpsT, debugNextFrame, debugPreviousFrame, debugFraction (vrmod_net_debug)

	state.list = {entry, entry, ...}
		The same entries as an array. Loop from #list to 1 if anything in the loop could remove the current entry.

	state.Get(ply)					returns the entry or nil
	state.Lookup(ply)				same as Get, but notices entries that other addons added or removed through g_VR right away instead of within a
									second. Slower for players that are not in vr. For the public api and start hooks, not for hooks that run often
	state.Create(ply, entry)		adds an entry, replaces the previous one if there is one. Returns the entry
	state.Remove(ply)				removes and returns the entry. Works with players that are not valid anymore
	state.Iterate()					for i, entry in state.Iterate() do ... end, the current entry can be removed in the loop

	state.Cache(name)
		Returns a table for private per player data, keyed by the player entity. The data stays when the player leaves vr or dies, and is
		dropped when the player disconnects. Players have to be known to the state (state.Create or state.Track) before they are used as a key.

	UserIDs identify players in things that outlive an entity (exit messages, disconnects, player entity recreated by a full update). They are
	unique per connection. SteamIDs are not, all bots have the same one, so those are only used for g_VR and for addons that pass a SteamID:

	state.Track(ply)				makes a player known without creating an entry, returns the SteamID
	state.FindPlayer(steamid, userid)	returns the player, or false. Can return an invalid player if the entity is gone but there is still data for it.
									The steamid is only used if there is no userid
	state.Forget(ply)				removes everything about a player (disconnect)
	state.steamids[ply], state.userids[ply]		ids of the known players, also work with players that are not valid anymore

	hook VRMod_PlayerRebound( ply, oldPly ) (client)
		The entity of a known player was created again. Entries and caches are already moved to the new entity (which can also be the same
		object as before), but entity callbacks need to be added again.


	g_VR is a compatibility shim for other addons, vrmod itself doesn't use it:

		g_VR					is state.session
		g_VR.net[steamid]		(client) is the same table as state.players[ply]
		g_VR[steamid]			(server) is the same table as state.players[ply]

	These are plain tables without metatables, so reading, writing fields and pairs() all work. Adding, replacing or removing a whole
	entry through g_VR (or replacing g_VR.net) can't be noticed right away. The public vrmod.* functions and StartCharacterSystem check for it
	(state.Lookup), for everything else state.Sync() picks it up within a second and before join and exit messages are handled. A table that
	already belongs to another player is copied. No start or exit hooks are run for that, same as before. Replacing the g_VR global itself is not supported.

--]]

vrmod = vrmod or {}

--everything survives autorefresh
local state = vrmod.state or {}
vrmod.state = state

state.session = state.session or istable(g_VR) and g_VR or {}
state.players = state.players or {}
state.list = state.list or {}
state.steamids = state.steamids or {} --player -> steamid
state.userids = state.userids or {} --player -> userid
state.tracked = state.tracked or {} --steamid -> player
state.connections = state.connections or {} --userid -> player
state.caches = state.caches or {}

local session, players, list, caches = state.session, state.players, state.list, state.caches
local steamids, userids, tracked, connections = state.steamids, state.userids, state.tracked, state.connections

g_VR = session --the only place where this global is used

--the table where other addons expect to find the entries by steamid
local function GetLegacyTable()
	if SERVER then return session end
	if not istable(session.net) then
		session.net = {}
	end
	return session.net
end
GetLegacyTable()

local function Attach(ply, steamid, entry)
	if entry.player and not rawequal(entry.player, ply) and players[entry.player] == entry then --another addon used the same table for two players
		local original = entry
		entry = {}
		for k,v in pairs(original) do
			entry[k] = v
		end
		entry.frames = original.frames and {unpack(original.frames)}
		entry.ownFrame, entry.latestFrameWorld, entry.heldItems = nil, nil, nil --these get modified in place
	end
	entry.player, entry.steamid = ply, steamid
	if CLIENT then
		entry.frames = entry.frames or {}
		entry.latestFrameIndex = entry.latestFrameIndex or 0
		entry.buffering = entry.buffering ~= false
		entry.debugState = entry.debugState or "buffering (initial)"
		entry.debugTickCount = entry.debugTickCount or 0
	end
	players[ply] = entry
	list[#list+1] = entry
	return entry
end

local function Detach(entry)
	players[entry.player] = nil
	for i = 1,#list do
		if list[i] == entry then
			list[i] = list[#list]
			list[#list] = nil
			break
		end
	end
end

--moves everything to the new entity of the same player
local function Rebind(old, new)
	if steamids[new] then --already known separately, that data is newer
		state.Forget(old)
		return
	end
	local steamid, userid = steamids[old], userids[old]
	for k,v in pairs(caches) do
		v[new] = v[old]
		v[old] = nil
	end
	local entry = players[old]
	if entry then
		players[old] = nil
		players[new] = entry
		entry.player = new
	end
	steamids[old], userids[old] = nil, nil
	steamids[new], userids[new] = steamid, userid
	connections[userid] = new
	if rawequal(tracked[steamid], old) then
		tracked[steamid] = new
	end
	if CLIENT then
		hook.Run("VRMod_PlayerRebound", new, old)
	end
end

--returns the new entity if the entity of a known player was created again
local function FindRecreated(old)
	local ply = Player(userids[old])
	return IsValid(ply) and not rawequal(ply, old) and ply or nil
end

function state.Get(ply)
	return players[ply]
end

--entries can be added, replaced or removed through the legacy table without us noticing, so compare
function state.Lookup(ply)
	local entry = players[ply]
	local legacy = GetLegacyTable()
	if entry then
		if legacy[entry.steamid] == entry or not rawequal(tracked[entry.steamid], ply) then return entry end
	else
		if next(legacy) == nil or not IsValid(ply) or not ply:IsPlayer() then return end
		local steamid = ply:SteamID()
		local current = legacy[steamid]
		if not istable(current) or current.steamid == steamid and current.player and players[current.player] == current then return end
	end
	state.Sync()
	return players[ply]
end

function state.Track(ply)
	local steamid = ply:SteamID()
	if steamids[ply] == steamid then return steamid end
	local userid = ply:UserID()
	local old = connections[userid]
	if old and not IsValid(old) then
		Rebind(old, ply)
		if steamids[ply] == steamid then return steamid end
	end
	state.Forget(ply) --only does something if the steamid changed
	steamids[ply], userids[ply] = steamid, userid
	connections[userid] = ply
	tracked[steamid] = ply --if there's another player with the same steamid (bots), the most recent one gets the steamid
	return steamid
end

function state.Create(ply, entry)
	entry = entry or {}
	local steamid = state.Track(ply)
	if players[ply] then
		Detach(players[ply])
	end
	Attach(ply, steamid, entry)
	if rawequal(tracked[steamid], ply) then
		GetLegacyTable()[steamid] = entry
	end
	return entry
end

function state.Remove(ply)
	local entry = players[ply]
	if not entry then return end
	Detach(entry)
	if rawequal(tracked[entry.steamid], ply) then
		GetLegacyTable()[entry.steamid] = nil
	end
	return entry
end

function state.Forget(ply)
	local steamid, userid = steamids[ply], userids[ply]
	if not steamid then return end
	state.Remove(ply)
	for k,v in pairs(caches) do
		v[ply] = nil
	end
	steamids[ply], userids[ply] = nil, nil
	if rawequal(connections[userid], ply) then
		connections[userid] = nil
	end
	if rawequal(tracked[steamid], ply) then
		tracked[steamid] = nil
	end
end

function state.FindPlayer(steamid, userid)
	local known
	if userid then
		known = connections[userid]
	else
		known = tracked[steamid]
	end
	if IsValid(known) then return known end
	local ply = known and FindRecreated(known)
	if ply then
		Rebind(known, ply)
		return ply
	end
	if userid then
		ply = Player(userid)
		ply = IsValid(ply) and ply
	else
		ply = player.GetBySteamID(steamid)
	end
	return ply or known or false
end

local function iterator(tab, i)
	i = i - 1
	local entry = tab[i]
	if entry then
		return i, entry
	end
end

function state.Iterate()
	return iterator, list, #list+1
end

function state.Cache(name)
	caches[name] = caches[name] or {}
	return caches[name]
end

function state.Sync()
	local legacy = GetLegacyTable()
	--players whose entity is gone
	local rebound
	for ply in pairs(steamids) do
		if IsValid(ply) then continue end
		local new = FindRecreated(ply)
		if new then
			rebound = rebound or {}
			rebound[new] = ply
		elseif SERVER then
			state.Forget(ply)
		end
	end
	if rebound then
		for new, old in pairs(rebound) do
			Rebind(old, new)
		end
	end
	--entries that were replaced or removed by something else
	for i = #list,1,-1 do
		local entry = list[i]
		local ply, steamid = entry.player, entry.steamid
		local current = legacy[steamid]
		if current == entry or not rawequal(tracked[steamid], ply) then continue end
		Detach(entry)
		if istable(current) then
			legacy[steamid] = Attach(ply, steamid, current)
		end
	end
	--entries that were added by something else
	for steamid, entry in pairs(legacy) do
		if not istable(entry) or not isstring(steamid) or players[tracked[steamid]] == entry then continue end
		local ply = player.GetBySteamID(steamid)
		if ply and not players[ply] then
			state.Track(ply)
			legacy[steamid] = Attach(ply, steamid, entry)
		end
	end
end

timer.Create("vrmod_state_sync",1,0,state.Sync)

if CLIENT then

	--a full update can recreate player entities. Sync would find them too, this is just faster
	hook.Add("NetworkEntityCreated","vrmod_state",function(ent)
		if next(connections) == nil or not ent:IsPlayer() then return end
		local old = connections[ent:UserID()]
		if not old then return end
		if rawequal(old, ent) then
			hook.Run("VRMod_PlayerRebound", ent, old)
		elseif not IsValid(old) then
			Rebind(old, ent)
		end
	end)

end
