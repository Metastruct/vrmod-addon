# VRMod

[![Report a problem](https://img.shields.io/badge/Report_a_problem-d73a4a?style=for-the-badge&logo=github)](https://github.com/Metastruct/vrmod-addon/issues/new)
[![All issues](https://img.shields.io/badge/All_issues-444444?style=for-the-badge&logo=github)](https://github.com/Metastruct/vrmod-addon/issues)
[![Get the module](https://img.shields.io/badge/Get_the_module-1f6feb?style=for-the-badge&logo=github)](https://github.com/Metastruct/vrmod#download)

Virtual reality for Garry's Mod, with full body tracking. This is Metastruct's version of the original VRMod.

> [!WARNING]
> **Experimental, and mostly written by AI.** The changes since December 2026 were written with Claude (Anthropic) and directed and
> tried out in the headset by a person. Nobody has reviewed all of the code. Expect bugs, and please report them.

## Why this exists

The [Metastruct](https://metastruct.net) servers use VRMod, so we keep a version that works with them and with the current game.
It is not on the Steam Workshop. For now it is maintained for Metastruct, and other servers may need changes.

## Usage

You need the module and the addon first, see [Installing](#installing).

1. Turn on the headset and controllers and start SteamVR.
2. Start Garry's Mod from Steam as usual, on the desktop.
3. Join a server that has the addon.
4. Open the console, enter `vrmod_start`, then close the console and all menus. VR starts when they are closed.
   Until then the headset doesn't show the game.
5. `vrmod_stop` (older versions: `vrmod_exit`) leaves VR again. `vrmod` opens the settings.

The buttons and menus are explained in [Controls and menus](CONTROLS.md).

### Linux with Monado

[Monado](https://vronlinux.org/docs/fossvr/monado/) replaces SteamVR and has less lag: with our Valve Index, turning the head lagged noticeably in SteamVR and not in Monado.
Games made for SteamVR also need [xrizer](https://vronlinux.org/docs/fossvr/xrizer/) to run on it. The [guide on vronlinux.org](https://vronlinux.org/docs/fossvr/) explains how to set up both and which headsets work.

1. Close SteamVR.
2. **Turn on the headset, controllers and trackers, then start Monado**, for example with Start in [Envision](https://vronlinux.org/docs/fossvr/envision/).
   Monado only finds what is on when it starts.
3. Tell the game to use Monado and xrizer. In Steam, right click on the game, Properties, Launch Options:
   ```
   VR_OVERRIDE=/path/to/xrizer PRESSURE_VESSEL_IMPORT_OPENXR_1_RUNTIMES=1 PRESSURE_VESSEL_FILESYSTEMS_RW=$XDG_RUNTIME_DIR/monado_comp_ipc %command%
   ```
   Put the folder of your xrizer there. It has to be in your home folder. Remove the line again to use SteamVR.
   We start the game with a script that sets the same things, and have not tried this line in Steam.
   If VR doesn't start, see the guides for [Monado](https://vronlinux.org/docs/fossvr/monado/#steam-and-openvr-apps) and [xrizer](https://github.com/Supreeeme/xrizer#steam-linux-runtime).
4. Start the game from Steam and continue with joining a server, as above.

Enter `vrmod_stop` (older versions: `vrmod_exit`) before you stop Monado, otherwise the game crashes. That happens in xrizer, not in VRMod.
After starting Monado again, or to add a controller you turned on later, stop the game, start Monado again, then the game.

## Installing

1. **The binary module:** it is in its own repository, **[Metastruct/vrmod](https://github.com/Metastruct/vrmod)**.
   Every player who wants to use VR needs it, and the 64-bit game (beta branch `x86-64` in Steam). The 32-bit game is not supported.
   The addon also runs with the older VRMod modules from version 20 on, but without the things marked with * below.
2. **This addon:** put it into `garrysmod/addons/vrmod-addon`, on the server too. Don't use it together with another VRMod.
3. Start VR as described under [Usage](#usage).

## Controls

**[Controls and menus](CONTROLS.md)** explains the buttons for Valve Index and Quest, the menus, and what tapping twice and holding do.

The short version: tap **B** on the right hand for the main menu, hold it for the quick menu.

## Who made it

- **Catse** made the original [VRMod](https://steamcommunity.com/sharedfiles/filedetails/?id=1678408548).
- **DEXTER** fixed an exploit with doors, and **Earu** helped to look for a bug.
- **Metastruct** made the changes below.
- The module has its own list of [who made it](https://github.com/Metastruct/vrmod#who-made-it).

## Our changes

### Windows and Linux

**Menus**
- New main menu with nearly all settings, that can be moved with the grip
- New quick menu while the menu button is held: move the hand towards noclip, undo, your favourite weapons and more, then let go
- Keyboard for every text field, and a number pad
- Weapons in columns in front of the hand
- New chat messages appear above the left hand, kill feed, notices and tooltips above the right hand
- Microphone button: tap to switch the microphone, hold for the scoreboard, tap twice for the chat.
  Vive wands and Windows Mixed Reality have no default button for it
- Own speech bubble that shows how loud you are, off by default *
- Object menu for props, and spawning with the tool gun

**Body**
- Full body calibration with spoken help, that can be cancelled and finds out which tracker is where
- The body follows player models that change while in VR, for example with Outfitter
- Ears, hats and other parts of the player model's own head are no longer in front of the eyes
- Guided height adjustment, and a mirror that can be placed anywhere

**Hands and movement**
- Easier grabbing, with vibration when something can be picked up
- Physics gun: the stick moves the object, the grip freezes it
- The stick sets the speed from walking to running, or automatic sprint
- Noclip flies where you look
- Others see the teleport beam, and servers can also allow teleporting for players without noclip (hook `CanPlayerTeleport`)
- Walking goes on while the SteamVR menu is open *
- New default bindings. With our module they are separate from the ones for normal Garry's Mod, so that old changed bindings don't hide them *

**For servers and developers**
- Most of the new menus and displays have hooks to change or replace them, and many can be turned off in the settings
- Other addons can now also add whole pages, switches and sliders to the main menu, and items to the quick menu.
  `vrmod.AddInGameMenuItem` still works
- State is kept for each player entity. `g_VR` still works for old addons
- Tests that run without the game: `luajit tests/run.lua`

**Picture, sound and performance**
- The headset keeps its picture when the game window loses focus
- Sounds of chatsounds come from the right direction
- Less work for every VR player that is visible
- A page with the performance settings, and frame rate limits for VR *

### Windows

- The number pad presses real keys in the game *
- The 20 fps limit when the game window is not focused can be turned off on the performance page *

### Linux

- Multicore rendering *
- No 20 fps limit when the game window is not focused *
- Works with Monado and xrizer, without SteamVR. Body trackers need our module there, and their roles must have been set in SteamVR once *
- Buttons that xrizer lets go without telling are noticed

\* needs our [module](https://github.com/Metastruct/vrmod)

### What was tested

Mostly on Linux with a Valve Index and three trackers. On Windows only a little. There are bindings for other headsets such as the Quest,
but we have hardly tried them.

Known problem on Linux: with SteamVR the game can get slower and slower. Monado with xrizer does not have this.

What is still open is in [TODO.md](TODO.md) and in the [issues](https://github.com/Metastruct/vrmod-addon/issues).

## Licence

BSD-3-Clause, see [LICENSE](LICENSE).
