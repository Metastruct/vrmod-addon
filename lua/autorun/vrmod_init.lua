--Everything is loaded from here, in this order. "core" has to be first, the rest only needs core.
local files = {
	core = { "state", "api", "session", "overlay", "network", "cardboard" },
	input = { "bindings", "action_editor", "actions", "locomotion", "teleport", "auto_sprint", "seated", "microphone", "menu_button" },
	ui = { "panels", "menu_api", "main_menu", "controls_page", "settings", "popups", "spawnmenu", "keyboard", "keypad", "chat", "scoreboard", "weapon_select", "weapon_slots", "weapon_status", "mirror", "height_adjust",
		"hud", "quick_menu", "favourite_weapons", "quick_menu_custom", "object_menu", "focus_hint", "hand_info", "hand_chat", "voice_bubble", "worldtips", "map_browser", "help_speech", "changelog", "halos" },
	body = { "bonemath", "character", "full_body", "hands", "playermodel", "face_tracking" },
	interaction = { "grab_feedback", "pickup", "pickup_arcvr", "climbing", "doors", "flashlight", "physgun", "viewmodel_info" },
	hacks = { "spawn_with_toolgun", "icon_clipping" },
	pages = { "settings_page" },
}

for _,folder in ipairs({"core", "input", "ui", "body", "interaction", "hacks", "pages"}) do
	for _,name in ipairs(files[folder]) do
		local path = "vrmod/"..folder.."/"..name..".lua"
		AddCSLuaFile(path)
		include(path)
	end
end

--Files that other addons put in lua/vrmod or its numbered folders. The files of older versions of this addon
--are skipped, in case those are still there after an update.
local old = {}
for _,name in ipairs({
	"0/vrmod_api", "1/vrmod_doors", "cardboardmod", "vrmod", "vrmod_actioneditor", "vrmod_changelog", "vrmod_character",
	"vrmod_character_fbt", "vrmod_character_hands", "vrmod_climbing", "vrmod_dermapopups", "vrmod_flashlight", "vrmod_halos",
	"vrmod_hud", "vrmod_input", "vrmod_locomotion", "vrmod_mapbrowser", "vrmod_menu", "vrmod_network", "vrmod_pickup",
	"vrmod_pickup_arcvr", "vrmod_pmchange", "vrmod_seated", "vrmod_spawnmenu_contextmenu", "vrmod_sranipal",
	"vrmod_steamvr_bindings", "vrmod_ui", "vrmod_ui_chat", "vrmod_ui_heightadjust", "vrmod_ui_quickmenu", "vrmod_ui_weaponselect",
	"vrmod_viewmodelinfo", "vrmod_worldtips",
}) do
	old["vrmod/"..name..".lua"] = true
end

local paths = {}
local _, folders = file.Find("vrmod/*","LUA")
for _,folder in ipairs(folders) do
	if tonumber(folder) then
		paths[#paths+1] = folder
	end
end
table.sort(paths, function(a,b) return tonumber(a) < tonumber(b) end)
for k,folder in ipairs(paths) do
	paths[k] = "vrmod/"..folder.."/"
end
paths[#paths+1] = "vrmod/"

for _,path in ipairs(paths) do
	for _,name in ipairs(file.Find(path.."*.lua","LUA")) do
		if old[path..name] then continue end
		AddCSLuaFile(path..name)
		include(path..name)
	end
end
