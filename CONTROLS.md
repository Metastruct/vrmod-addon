# Controls and menus

These are the default bindings. In the game you find them in the main menu under **Controls**, where every button lights up when you press it.
If something does nothing, look at the [tricky parts](#tricky-parts) first.

- [One button, three things](#one-button-three-things)
- [Valve Index](#valve-index) and [Quest / Touch](#quest--touch)
- [Menus](#menus): [main menu](#main-menu), [quick menu](#quick-menu), [weapon menu](#weapon-menu)
- [Things to do with the hands](#things-to-do-with-the-hands)
- [Full body tracking](#full-body-tracking)
- [Tricky parts](#tricky-parts)

## One button, three things

Two buttons do something different when you **tap** them, **tap them twice** quickly or **hold** them:

![Menu button: tap for the main menu, twice for the last weapon, hold for the quick menu. Microphone button: tap for the microphone, twice for the chat, hold for the scoreboard](docs/tap-and-hold.svg)

- Tapping happens when you let go. Holding starts after about a third of a second.
- For two taps, press again within about a third of a second. The main menu may show up for a moment in between, that is normal.
- The quick menu and the last weapon can be turned off in the main menu under Settings.

## Valve Index

![Valve Index controllers with numbered buttons](docs/controls-index.svg)

| | Left hand | Right hand |
|---|---|---|
| **Trigger** | In menus: right click | Fire. In menus: click |
| **Stick** | Walk, all the way: run. Press: sprint | Left / right: turn. Up: secondary fire. Down: flashlight. In menus: scroll |
| **Trackpad (press)** | Hold and aim, let go: teleport | Weapon menu. In menus: right click |
| **A** | Tap: microphone. Twice: chat. Hold: scoreboard | Jump |
| **B** | Reload | Tap: main menu. Twice: last weapon. Hold: quick menu |
| **Grip (squeeze)** | Pick up, use | Pick up, use, move menus. Physics gun: freeze |

**In a vehicle**

| | Left hand | Right hand |
|---|---|---|
| **Trigger** | Reverse | Accelerate, pull it through for turbo |
| **Stick** | Steer. In menus: scroll | Press: menu button |
| **A** | Microphone | Handbrake |
| **B** | Leave the vehicle | Fire turret |

## Quest / Touch

We have hardly tried these. Please [tell us](https://github.com/Metastruct/vrmod-addon/issues/new) if something is wrong.

![Quest controllers with numbered buttons](docs/controls-quest.svg)

| | Left hand | Right hand |
|---|---|---|
| **Trigger** | Reload. In menus: right click | Fire. In menus: click |
| **Stick** | Walk, all the way: run. Press: sprint | Left / right: turn. Up: secondary fire. Down: flashlight. In menus: scroll. Press: weapon menu, in menus: right click |
| **X / A** | X, tap: microphone. Twice: chat. Hold: scoreboard | A: jump |
| **Y / B** | Y, hold and aim, let go: teleport | B, tap: main menu. Twice: last weapon. Hold: quick menu |
| **Grip** | Pick up, use | Pick up, use, move menus. Physics gun: freeze |

**In a vehicle**

| | Left hand | Right hand |
|---|---|---|
| **Trigger** | Reverse | Accelerate |
| **Stick** | Steer. In menus: scroll | Press: menu button |
| **X / A** | X: microphone | A: handbrake |
| **Y / B** | Y: leave the vehicle | B: turbo |
| **Grip** | | Fire turret |

There are bindings for Vive wands, Vive Cosmos and Windows Mixed Reality too. The page Controls in the game shows them.

## Menus

Point at a menu with the **right hand**. The right trigger clicks, the left trigger is a right click, and the stick scrolls.

**To move a menu**, point at it, hold the right grip and move the hand. Meanwhile the right stick moves it closer or away and turns it.
"Reset menu position" in the settings brings it back.

Clicking on a text field opens a keyboard.

### Main menu

Tap the menu button. It has the spawn menu, chat, context menu, mirror, noclip, undo, number pad and full body calibration,
and pages for the quick menu, controls, performance and settings.

While the spawn menu or the context menu is open, a tap closes that one.

### Quick menu

![Quick menu: up spawn menu, down noclip, left undo, right context menu, forward object menu, back weapons](docs/quick-menu.svg)

Hold the menu button, move the hand about 5 cm in one direction and let go. To choose nothing, let go in the middle.
Every direction has its own sound and vibration, so after a while you don't need to look.

- The directions turn with your hand.
- **Weapons ...** is behind the hand. Let go at once for all weapons, or **stay there for a moment**: then your favourites open around the hand.
- By default those are: up empty hands, right physics gun, left tool gun, down pistol (or crowbar), forward the last weapon, back gravity gun.
- Choose your favourites, or something else for that place, in the main menu under **Quick menu**.
- **Forward** is only there while you point at something that has a menu, like the right click in the context menu on the desktop.
  It doesn't work with the gravity gun in the hand.

### Weapon menu

The weapons stand in columns in front of the hand. There are two ways:

- **Hold** the button, move the hand to a weapon and let go.
- **Tap** it: the menu stays open. Move the hand to a weapon, then pull the trigger or press the button again.

In the middle nothing is chosen. The button does nothing while the right hand holds an object.

## Things to do with the hands

- **Pick up:** move the hand to an object until it vibrates, then grip. With Index you can relax the grip afterwards, it only falls when you open the hand.
- **Physics gun:** hold the trigger on an object. Right stick up and down moves it away and closer. The right grip freezes it.
  Hold the **left** grip to turn it with the left stick. Otherwise you can still walk.
- **Mirror:** point at it and move it like a menu.
- **Teleport:** a red beam means that you can't go there: too far, out of sight or not allowed. The server decides who may teleport, usually those who may use noclip.
- **Noclip** flies where you look.
- **Crouch** by really crouching.
- New chat messages are above the left hand, the kill feed and notices above the right hand. Look at a hand to see them better.

## Full body tracking

You need three trackers: waist, left foot and right foot.

1. Choose "Calibrate Full-body Tracking" in the main menu.
2. Stand inside the model that appears, facing the same way.
3. Hold still and pull **both triggers**.

A voice and a sign on your left explain it. To cancel, walk away or use the menu. Full body pauses while you walk with the stick and while you are in a vehicle.
"Turn off full body" in the main menu turns it off.

## Tricky parts

- **The microphone doesn't turn on.** On every new server the game must ask you first, and it asks on the desktop. The first press only tells you so.
  Then **press twice quickly** while the message is there, take off the headset and answer the question. During that message two presses don't open the chat.
- **Clicks do nothing.** The game window has lost the focus, or the game's own menu is open. A note at the right hand tells you which.
  Click the game window on the desktop, or hold the menu button and move the hand forward to "Close game menu".
- **The menu button is somewhere else in vehicles:** press the right stick.
- **The stick doesn't fire or switch the flashlight** while you point at a menu or hold something with the physics gun. It scrolls or moves the object then.
- **A tap opened the weapon menu and nothing was chosen.** That is on purpose, see [weapon menu](#weapon-menu).
- **The right controller is off or its battery is empty.** The menu button is on it, so the menu can't be opened in VR.
  Enter `vrmod` in the console on the desktop for the settings, or `vrmod_stop` to leave VR.
- **You changed the bindings in SteamVR.** Then your own ones count, and this page doesn't show them.
