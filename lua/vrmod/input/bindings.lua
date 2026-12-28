if SERVER then return end

local session = vrmod.state.session

session.action_manifest = [[
{
	"default_bindings": [
		{
			"controller_type": "vive_controller",
			"binding_url": "vrmod_bindings_vive_controller.txt"
		},
		{
			"controller_type": "oculus_touch",
			"binding_url": "vrmod_bindings_oculus_touch.txt"
		},
		{
			"controller_type": "holographic_controller",
			"binding_url": "vrmod_bindings_holographic_controller.txt"
		},
		{
			"controller_type": "knuckles",
			"binding_url": "vrmod_bindings_knuckles.txt"
		},
		{
			"controller_type": "vive_cosmos_controller",
			"binding_url": "vrmod_bindings_vive_cosmos_controller.txt"
		},
		{
			"controller_type": "vive_tracker_left_foot",
			"binding_url": "vrmod_bindings_vive_tracker_left_foot.txt"
		},
		{
			"controller_type": "vive_tracker_right_foot",
			"binding_url": "vrmod_bindings_vive_tracker_right_foot.txt"
		},
		{
			"controller_type": "vive_tracker_waist",
			"binding_url": "vrmod_bindings_vive_tracker_waist.txt"
		}
	], 
	
	"actions": [

		{
			"name": "/actions/base/in/pose_lefthand",
			"type": "pose"
		},
		{
			"name": "/actions/base/in/pose_righthand",
			"type": "pose"
		},
		{
			"name": "/actions/base/in/pose_leftfoot",
			"type": "pose"
		},
		{
			"name": "/actions/base/in/pose_rightfoot",
			"type": "pose"
		},
		{
			"name": "/actions/base/in/pose_waist",
			"type": "pose"
		},
		{
			"name": "/actions/base/in/skeleton_lefthand",
			"type": "skeleton",
			"skeleton": "/skeleton/hand/left"
		},
		{
			"name": "/actions/base/in/skeleton_righthand",
			"type": "skeleton",
			"skeleton": "/skeleton/hand/right"
		},
		{
			"name": "/actions/base/out/vibration_left",
			"type": "vibration"
		},
		{
			"name": "/actions/base/out/vibration_right",
			"type": "vibration"
		},

		{
			"name": "/actions/main/in/boolean_primaryfire",
			"type": "boolean"
		},
		{
			"name": "/actions/main/in/vector1_primaryfire",
			"type": "vector1"
		},
		{
			"name": "/actions/main/in/boolean_secondaryfire",
			"type": "boolean"
		},
		{
			"name": "/actions/main/in/boolean_left_primaryfire",
			"type": "boolean"
		},
		{
			"name": "/actions/main/in/vector1_left_primaryfire",
			"type": "vector1"
		},
		{
			"name": "/actions/main/in/boolean_left_secondaryfire",
			"type": "boolean"
		},
		{
			"name": "/actions/main/in/boolean_changeweapon",
			"type": "boolean"
		},
		{
			"name": "/actions/main/in/boolean_use",
			"type": "boolean"
		},
		{
			"name": "/actions/main/in/boolean_spawnmenu",
			"type": "boolean"
		},
		{
			"name": "/actions/main/in/vector2_walkdirection",
			"type": "vector2"
		},
		{
			"name": "/actions/main/in/boolean_walk",
			"type": "boolean"
		},
		{
			"name": "/actions/main/in/boolean_flashlight",
			"type": "boolean"
		},
		{
			"name": "/actions/main/in/boolean_turnleft",
			"type": "boolean"
		},
		{
			"name": "/actions/main/in/boolean_turnright",
			"type": "boolean"
		},
		{
			"name": "/actions/main/in/vector2_smoothturn",
			"type": "vector2"
		},
		{
			"name": "/actions/main/in/boolean_chat",
			"type": "boolean"
		},
		{
			"name": "/actions/main/in/boolean_reload",
			"type": "boolean"
		},
		{
			"name": "/actions/main/in/boolean_jump",
			"type": "boolean"
		},
		{
			"name": "/actions/main/in/boolean_crouch",
			"type": "boolean"
		},
		{
			"name": "/actions/main/in/boolean_left_pickup",
			"type": "boolean"
		},
		{
			"name": "/actions/main/in/boolean_right_pickup",
			"type": "boolean"
		},
		{
			"name": "/actions/main/in/boolean_undo",
			"type": "boolean"
		},
		{
			"name": "/actions/main/in/boolean_mute",
			"type": "boolean"
		},
		{
			"name": "/actions/main/in/boolean_sprint",
			"type": "boolean"
		},
		{
			"name": "/actions/main/in/boolean_slowwalk",
			"type": "boolean",
			"requirement": "optional"
		},

		{
			"name": "/actions/driving/in/vector1_forward",
			"type": "vector1"
		},
		{
			"name": "/actions/driving/in/vector1_reverse",
			"type": "vector1"
		},
		{
			"name": "/actions/driving/in/boolean_turbo",
			"type": "boolean"
		},
		{
			"name": "/actions/driving/in/vector2_steer",
			"type": "vector2"
		},
		{
			"name": "/actions/driving/in/boolean_handbrake",
			"type": "boolean"
		},
		{
			"name": "/actions/driving/in/boolean_exit",
			"type": "boolean"
		},
		{
			"name": "/actions/driving/in/boolean_turret",
			"type": "boolean"
		},
		{
			"name": "/actions/driving/in/boolean_spawnmenu",
			"type": "boolean"
		},
		{
			"name": "/actions/driving/in/boolean_mute",
			"type": "boolean"
		},
		{
			"name": "/actions/driving/in/boolean_left_pickup",
			"type": "boolean"
		},
		{
			"name": "/actions/driving/in/boolean_right_pickup",
			"type": "boolean"
		}
	],

	"action_sets": [
		{
			"name": "/actions/base",
			"usage": "leftright"
		},
		{
			"name": "/actions/main",
			"usage": "leftright"
		},
		{
			"name": "/actions/driving",
			"usage": "leftright"
		}
	],

	"localization" : [
		{
			"language_tag": "en_us",

			"/actions/base" : "Base",
			"/actions/main" : "On Foot",
			"/actions/driving" : "In Vehicle",

			"/actions/base/in/pose_lefthand" : "Left Hand Pose",
			"/actions/base/in/pose_righthand" : "Right Hand Pose",
			"/actions/base/in/skeleton_lefthand" : "Left Hand Skeleton",
			"/actions/base/in/skeleton_righthand" : "Right Hand Skeleton",
			"/actions/base/out/vibration_left" : "Left Haptic Feedback",
			"/actions/base/out/vibration_right" : "Right Haptic Feedback",
			
			"/actions/main/in/boolean_primaryfire" : "Primary Fire",
			"/actions/main/in/vector1_primaryfire" : "Primary Fire (Analog)",
			"/actions/main/in/boolean_secondaryfire" : "Secondary Fire",
			"/actions/main/in/boolean_changeweapon" : "Weapon Menu",
			"/actions/main/in/boolean_use" : "Use",
			"/actions/main/in/boolean_spawnmenu" : "Quickmenu",
			"/actions/main/in/vector2_walkdirection" : "Walk Direction",
			"/actions/main/in/boolean_walk" : "Enable Walking",
			"/actions/main/in/boolean_flashlight" : "Flashlight",
			"/actions/main/in/boolean_turnleft" : "Snap Turn Left",
			"/actions/main/in/boolean_turnright" : "Snap Turn Right",
			"/actions/main/in/vector2_smoothturn" : "Smooth Turn",
			"/actions/main/in/boolean_chat" : "Teleport",
			"/actions/main/in/boolean_reload" : "Reload",
			"/actions/main/in/boolean_jump" : "Jump",
			"/actions/main/in/boolean_crouch" : "Crouch",
			"/actions/main/in/boolean_left_pickup" : "Left Pickup",
			"/actions/main/in/boolean_right_pickup" : "Right Pickup",
			"/actions/main/in/boolean_undo" : "Undo",
			"/actions/main/in/boolean_mute" : "Microphone On/Off",
			"/actions/main/in/boolean_sprint" : "Sprint",
			"/actions/main/in/boolean_slowwalk" : "Walk Slowly",
			
			"/actions/driving/in/vector1_forward" : "Forward",
			"/actions/driving/in/vector1_reverse" : "Reverse",
			"/actions/driving/in/vector2_steer" : "Steer",
			"/actions/driving/in/boolean_turbo" : "Turbo",
			"/actions/driving/in/boolean_handbrake" : "Handbrake",
			"/actions/driving/in/boolean_turret" : "Turret",
			"/actions/driving/in/boolean_exit" : "Exit Vehicle",
			"/actions/driving/in/boolean_spawnmenu" : "Quickmenu",
			"/actions/driving/in/boolean_mute" : "Microphone On/Off",
			"/actions/driving/in/boolean_left_pickup" : "Left Pickup",
			"/actions/driving/in/boolean_right_pickup" : "Right Pickup"
		}
	]
}
]]

--##############################################################################
--##############################################################################
--##############################################################################
--##############################################################################
--##############################################################################

session.bindings_holographic = [[

{
   "action_manifest_version" : 0,
   "alias_info" : {},
   "app_key" : "system.generated.gmod.exe",
   "bindings" : {
      "/actions/base" : {
         "chords" : [],
         "haptics" : [
            {
               "output" : "/actions/base/out/vibration_left",
               "path" : "/user/hand/left/output/haptic"
            },
            {
               "output" : "/actions/base/out/vibration_right",
               "path" : "/user/hand/right/output/haptic"
            }
         ],
         "poses" : [
            {
               "output" : "/actions/base/in/pose_lefthand",
               "path" : "/user/hand/left/pose/raw"
            },
            {
               "output" : "/actions/base/in/pose_righthand",
               "path" : "/user/hand/right/pose/raw"
            }
         ],
         "skeleton" : [
            {
               "output" : "/actions/base/in/skeleton_lefthand",
               "path" : "/user/hand/left/input/skeleton/left"
            },
            {
               "output" : "/actions/base/in/skeleton_righthand",
               "path" : "/user/hand/right/input/skeleton/right"
            }
         ],
         "sources" : []
      },
      "/actions/driving" : {
         "sources" : [
            {
               "inputs" : {
                  "click" : {
                     "output" : "/actions/driving/in/boolean_spawnmenu"
                  }
               },
               "mode" : "button",
               "path" : "/user/hand/left/input/application_menu"
            },
            {
               "inputs" : {
                  "click" : {
                     "output" : "/actions/driving/in/boolean_turbo"
                  },
                  "pull" : {
                     "output" : "/actions/driving/in/vector1_forward"
                  }
               },
               "mode" : "trigger",
               "path" : "/user/hand/right/input/trigger"
            },
            {
               "inputs" : {
                  "pull" : {
                     "output" : "/actions/driving/in/vector1_reverse"
                  }
               },
               "mode" : "trigger",
               "path" : "/user/hand/left/input/trigger"
            },
            {
               "inputs" : {
                  "click" : {
                     "output" : "/actions/driving/in/boolean_turret"
                  }
               },
               "mode" : "button",
               "path" : "/user/hand/right/input/trackpad"
            },
            {
               "inputs" : {
                  "click" : {
                     "output" : "/actions/driving/in/boolean_exit"
                  }
               },
               "mode" : "button",
               "path" : "/user/hand/right/input/application_menu"
            },
            {
               "inputs" : {
                  "click" : {
                     "output" : "/actions/driving/in/boolean_handbrake"
                  },
                  "position" : {
                     "output" : "/actions/driving/in/vector2_steer"
                  }
               },
               "mode" : "trackpad",
               "path" : "/user/hand/left/input/trackpad"
            }
         ]
      },
      "/actions/main" : {
         "sources" : [
            {
               "inputs" : {
                  "click" : {
                     "output" : "/actions/main/in/boolean_left_primaryfire"
                  }
               },
               "mode" : "button",
               "path" : "/user/hand/left/input/trigger"
            },
            {
               "inputs" : {
                  "click" : {
                     "output" : "/actions/main/in/boolean_chat"
                  }
               },
               "mode" : "button",
               "path" : "/user/hand/left/input/application_menu"
            },
            {
               "inputs" : {
                  "click" : {
                     "output" : "/actions/main/in/boolean_jump"
                  },
                  "position" : {
                     "output" : "/actions/main/in/vector2_walkdirection"
                  },
                  "touch" : {
                     "output" : "/actions/main/in/boolean_walk"
                  }
               },
               "mode" : "trackpad",
               "path" : "/user/hand/left/input/trackpad"
            },
            {
               "inputs" : {
                  "center" : {
                     "output" : "/actions/main/in/boolean_changeweapon"
                  },
                  "east" : {
                     "output" : "/actions/main/in/boolean_turnright"
                  },
                  "north" : {
                     "output" : "/actions/main/in/boolean_secondaryfire"
                  },
                  "south" : {
                     "output" : "/actions/main/in/boolean_flashlight"
                  },
                  "west" : {
                     "output" : "/actions/main/in/boolean_turnleft"
                  }
               },
               "mode" : "dpad",
               "parameters" : {
                  "deadzone_pct" : "70",
                  "overlap_pct" : "0",
                  "sub_mode" : "click"
               },
               "path" : "/user/hand/right/input/trackpad"
            },
            {
               "inputs" : {
                  "click" : {
                     "output" : "/actions/main/in/boolean_spawnmenu"
                  }
               },
               "mode" : "button",
               "path" : "/user/hand/right/input/application_menu"
            },
            {
               "inputs" : {
                  "click" : {
                     "output" : "/actions/main/in/boolean_use"
                  }
               },
               "mode" : "button",
               "path" : "/user/hand/right/input/grip"
            },
            {
               "inputs" : {
                  "click" : {
                     "output" : "/actions/main/in/boolean_reload"
                  }
               },
               "mode" : "button",
               "path" : "/user/hand/left/input/grip"
            },
            {
               "inputs" : {
                  "pull" : {
                     "output" : "/actions/main/in/vector1_primaryfire"
                  }
               },
               "mode" : "trigger",
               "path" : "/user/hand/right/input/trigger"
            },
            {
               "inputs" : {
                  "click" : {
                     "output" : "/actions/main/in/boolean_primaryfire"
                  }
               },
               "mode" : "button",
               "path" : "/user/hand/right/input/trigger"
            },
            {
               "inputs" : {
                  "click" : {
                     "output" : "/actions/main/in/boolean_left_pickup"
                  }
               },
               "mode" : "button",
               "path" : "/user/hand/left/input/trigger"
            },
            {
               "inputs" : {
                  "click" : {
                     "output" : "/actions/main/in/boolean_sprint"
                  }
               },
               "mode" : "button",
               "path" : "/user/hand/left/input/grip"
            },
            {
               "inputs" : {
                  "click" : {
                     "output" : "/actions/main/in/boolean_right_pickup"
                  }
               },
               "mode" : "button",
               "path" : "/user/hand/right/input/trigger"
            },
            {
               "inputs" : {
                  "position" : {
                     "output" : "/actions/main/in/vector2_smoothturn"
                  }
               },
               "mode" : "trackpad",
               "parameters" : {
                  "deadzone_pct" : "70"
               },
               "path" : "/user/hand/right/input/trackpad"
            }
         ]
      }
   },
   "category" : "steamvr_input",
   "controller_type" : "holographic_controller",
   "description" : "default vrmod bindings",
   "name" : "default vrmod bindings",
   "options" : {},
   "simulated_actions" : []
}

]]

--##############################################################################
--##############################################################################
--##############################################################################
--##############################################################################
--##############################################################################

session.bindings_touch = [[
{
   "action_manifest_version" : 0,
   "alias_info" : {},
   "app_key" : "system.generated.gmod.exe",
   "bindings" : {
      "/actions/base" : {
         "chords" : [],
         "haptics" : [
            {
               "output" : "/actions/base/out/vibration_left",
               "path" : "/user/hand/left/output/haptic"
            },
            {
               "output" : "/actions/base/out/vibration_right",
               "path" : "/user/hand/right/output/haptic"
            }
         ],
         "poses" : [
            {
               "output" : "/actions/base/in/pose_lefthand",
               "path" : "/user/hand/left/pose/raw"
            },
            {
               "output" : "/actions/base/in/pose_righthand",
               "path" : "/user/hand/right/pose/raw"
            }
         ],
         "skeleton" : [
            {
               "output" : "/actions/base/in/skeleton_lefthand",
               "path" : "/user/hand/left/input/skeleton/left"
            },
            {
               "output" : "/actions/base/in/skeleton_righthand",
               "path" : "/user/hand/right/input/skeleton/right"
            }
         ],
         "sources" : []
      },
      "/actions/driving" : {
         "sources" : [
            {
               "inputs" : {
                  "click" : {
                     "output" : "/actions/driving/in/boolean_mute"
                  }
               },
               "mode" : "button",
               "path" : "/user/hand/left/input/x"
            },
            {
               "inputs" : {
                  "click" : {
                     "output" : "/actions/driving/in/boolean_spawnmenu"
                  }
               },
               "mode" : "button",
               "path" : "/user/hand/right/input/joystick"
            },
            {
               "inputs" : {
                  "pull" : {
                     "output" : "/actions/driving/in/vector1_forward"
                  }
               },
               "mode" : "trigger",
               "path" : "/user/hand/right/input/trigger"
            },
            {
               "inputs" : {
                  "pull" : {
                     "output" : "/actions/driving/in/vector1_reverse"
                  }
               },
               "mode" : "trigger",
               "path" : "/user/hand/left/input/trigger"
            },
            {
               "inputs" : {
                  "click" : {
                     "output" : "/actions/driving/in/boolean_turret"
                  }
               },
               "mode" : "button",
               "path" : "/user/hand/right/input/grip"
            },
            {
               "inputs" : {
                  "position" : {
                     "output" : "/actions/driving/in/vector2_steer"
                  }
               },
               "mode" : "joystick",
               "path" : "/user/hand/left/input/joystick"
            },
            {
               "inputs" : {
                  "click" : {
                     "output" : "/actions/driving/in/boolean_turbo"
                  }
               },
               "mode" : "button",
               "path" : "/user/hand/right/input/b"
            },
            {
               "inputs" : {
                  "click" : {
                     "output" : "/actions/driving/in/boolean_handbrake"
                  }
               },
               "mode" : "button",
               "path" : "/user/hand/right/input/a"
            },
            {
               "inputs" : {
                  "click" : {
                     "output" : "/actions/driving/in/boolean_exit"
                  }
               },
               "mode" : "button",
               "path" : "/user/hand/left/input/y"
            }
         ]
      },
      "/actions/main" : {
         "sources" : [
            {
               "inputs" : {
                  "click" : {
                     "output" : "/actions/main/in/boolean_left_primaryfire"
                  }
               },
               "mode" : "button",
               "path" : "/user/hand/left/input/trigger"
            },
            {
               "inputs" : {
                  "click" : {
                     "output" : "/actions/main/in/boolean_sprint"
                  },
                  "position" : {
                     "output" : "/actions/main/in/vector2_walkdirection"
                  }
               },
               "mode" : "joystick",
               "parameters" : {
                  "deadzone_pct" : "10"
               },
               "path" : "/user/hand/left/input/joystick"
            },
            {
               "inputs" : {
                  "click" : {
                     "output" : "/actions/main/in/boolean_left_pickup"
                  }
               },
               "mode" : "button",
               "path" : "/user/hand/left/input/grip"
            },
            {
               "inputs" : {
                  "click" : {
                     "output" : "/actions/main/in/boolean_use"
                  }
               },
               "mode" : "button",
               "path" : "/user/hand/left/input/grip"
            },
            {
               "inputs" : {
                  "click" : {
                     "output" : "/actions/main/in/boolean_walk"
                  }
               },
               "mode" : "button",
               "parameters" : {
                  "click_activate_threshold" : "0.1",
                  "click_deactivate_threshold" : "0.05",
                  "force_input" : "position"
               },
               "path" : "/user/hand/left/input/joystick"
            },
            {
               "inputs" : {
                  "click" : {
                     "output" : "/actions/main/in/boolean_primaryfire"
                  }
               },
               "mode" : "button",
               "path" : "/user/hand/right/input/trigger"
            },
            {
               "inputs" : {
                  "pull" : {
                     "output" : "/actions/main/in/vector1_primaryfire"
                  }
               },
               "mode" : "trigger",
               "path" : "/user/hand/right/input/trigger"
            },
            {
               "inputs" : {
                  "east" : {
                     "output" : "/actions/main/in/boolean_turnright"
                  },
                  "north" : {
                     "output" : "/actions/main/in/boolean_secondaryfire"
                  },
                  "south" : {
                     "output" : "/actions/main/in/boolean_flashlight"
                  },
                  "west" : {
                     "output" : "/actions/main/in/boolean_turnleft"
                  }
               },
               "mode" : "dpad",
               "parameters" : {
                  "deadzone_pct" : "90",
                  "overlap_pct" : "0",
                  "sub_mode" : "touch"
               },
               "path" : "/user/hand/right/input/joystick"
            },
            {
               "inputs" : {
                  "click" : {
                     "output" : "/actions/main/in/boolean_spawnmenu"
                  }
               },
               "mode" : "button",
               "path" : "/user/hand/right/input/b"
            },
            {
               "inputs" : {
                  "click" : {
                     "output" : "/actions/main/in/boolean_jump"
                  }
               },
               "mode" : "button",
               "path" : "/user/hand/right/input/a"
            },
            {
               "inputs" : {
                  "click" : {
                     "output" : "/actions/main/in/boolean_right_pickup"
                  }
               },
               "mode" : "button",
               "path" : "/user/hand/right/input/grip"
            },
            {
               "inputs" : {
                  "click" : {
                     "output" : "/actions/main/in/boolean_use"
                  }
               },
               "mode" : "button",
               "path" : "/user/hand/right/input/grip"
            },
            {
               "inputs" : {
                  "click" : {
                     "output" : "/actions/main/in/boolean_changeweapon"
                  }
               },
               "mode" : "button",
               "path" : "/user/hand/right/input/joystick"
            },
            {
               "inputs" : {
                  "click" : {
                     "output" : "/actions/main/in/boolean_reload"
                  }
               },
               "mode" : "button",
               "path" : "/user/hand/left/input/trigger"
            },
            {
               "inputs" : {
                  "click" : {
                     "output" : "/actions/main/in/boolean_chat"
                  }
               },
               "mode" : "button",
               "path" : "/user/hand/left/input/y"
            },
            {
               "inputs" : {
                  "click" : {
                     "output" : "/actions/main/in/boolean_mute"
                  }
               },
               "mode" : "button",
               "path" : "/user/hand/left/input/x"
            },
            {
               "inputs" : {
                  "position" : {
                     "output" : "/actions/main/in/vector2_smoothturn"
                  }
               },
               "mode" : "joystick",
               "parameters" : {
                  "deadzone_pct" : "10"
               },
               "path" : "/user/hand/right/input/joystick"
            }
         ]
      }
   },
   "category" : "steamvr_input",
   "controller_type" : "oculus_touch",
   "description" : "default vrmod bindings",
   "name" : "default vrmod bindings",
   "options" : {},
   "simulated_actions" : []
}

]]

--##############################################################################
--##############################################################################
--##############################################################################
--##############################################################################
--##############################################################################

session.bindings_vive = [[
{
   "action_manifest_version" : 0,
   "alias_info" : {},
   "app_key" : "system.generated.gmod.exe",
   "bindings" : {
      "/actions/base" : {
         "chords" : [],
         "haptics" : [
            {
               "output" : "/actions/base/out/vibration_left",
               "path" : "/user/hand/left/output/haptic"
            },
            {
               "output" : "/actions/base/out/vibration_right",
               "path" : "/user/hand/right/output/haptic"
            }
         ],
         "poses" : [
            {
               "output" : "/actions/base/in/pose_lefthand",
               "path" : "/user/hand/left/pose/raw"
            },
            {
               "output" : "/actions/base/in/pose_righthand",
               "path" : "/user/hand/right/pose/raw"
            }
         ],
         "skeleton" : [
            {
               "output" : "/actions/base/in/skeleton_lefthand",
               "path" : "/user/hand/left/input/skeleton/left"
            },
            {
               "output" : "/actions/base/in/skeleton_righthand",
               "path" : "/user/hand/right/input/skeleton/right"
            }
         ],
         "sources" : []
      },
      "/actions/driving" : {
         "sources" : [
            {
               "inputs" : {
                  "click" : {
                     "output" : "/actions/driving/in/boolean_spawnmenu"
                  }
               },
               "mode" : "button",
               "path" : "/user/hand/left/input/application_menu"
            },
            {
               "inputs" : {
                  "click" : {
                     "output" : "/actions/driving/in/boolean_turbo"
                  },
                  "pull" : {
                     "output" : "/actions/driving/in/vector1_forward"
                  }
               },
               "mode" : "trigger",
               "path" : "/user/hand/right/input/trigger"
            },
            {
               "inputs" : {
                  "pull" : {
                     "output" : "/actions/driving/in/vector1_reverse"
                  }
               },
               "mode" : "trigger",
               "path" : "/user/hand/left/input/trigger"
            },
            {
               "inputs" : {
                  "click" : {
                     "output" : "/actions/driving/in/boolean_turret"
                  }
               },
               "mode" : "button",
               "path" : "/user/hand/right/input/trackpad"
            },
            {
               "inputs" : {
                  "click" : {
                     "output" : "/actions/driving/in/boolean_exit"
                  }
               },
               "mode" : "button",
               "path" : "/user/hand/right/input/application_menu"
            },
            {
               "inputs" : {
                  "click" : {
                     "output" : "/actions/driving/in/boolean_handbrake"
                  },
                  "position" : {
                     "output" : "/actions/driving/in/vector2_steer"
                  }
               },
               "mode" : "trackpad",
               "path" : "/user/hand/left/input/trackpad"
            }
         ]
      },
      "/actions/main" : {
         "sources" : [
            {
               "inputs" : {
                  "click" : {
                     "output" : "/actions/main/in/boolean_left_primaryfire"
                  }
               },
               "mode" : "button",
               "path" : "/user/hand/left/input/trigger"
            },
            {
               "inputs" : {
                  "click" : {
                     "output" : "/actions/main/in/boolean_chat"
                  }
               },
               "mode" : "button",
               "path" : "/user/hand/left/input/application_menu"
            },
            {
               "inputs" : {
                  "click" : {
                     "output" : "/actions/main/in/boolean_jump"
                  },
                  "position" : {
                     "output" : "/actions/main/in/vector2_walkdirection"
                  },
                  "touch" : {
                     "output" : "/actions/main/in/boolean_walk"
                  }
               },
               "mode" : "trackpad",
               "path" : "/user/hand/left/input/trackpad"
            },
            {
               "inputs" : {
                  "center" : {
                     "output" : "/actions/main/in/boolean_changeweapon"
                  },
                  "east" : {
                     "output" : "/actions/main/in/boolean_turnright"
                  },
                  "north" : {
                     "output" : "/actions/main/in/boolean_secondaryfire"
                  },
                  "south" : {
                     "output" : "/actions/main/in/boolean_flashlight"
                  },
                  "west" : {
                     "output" : "/actions/main/in/boolean_turnleft"
                  }
               },
               "mode" : "dpad",
               "parameters" : {
                  "deadzone_pct" : "70",
                  "overlap_pct" : "0",
                  "sub_mode" : "click"
               },
               "path" : "/user/hand/right/input/trackpad"
            },
            {
               "inputs" : {
                  "click" : {
                     "output" : "/actions/main/in/boolean_spawnmenu"
                  }
               },
               "mode" : "button",
               "path" : "/user/hand/right/input/application_menu"
            },
            {
               "inputs" : {
                  "click" : {
                     "output" : "/actions/main/in/boolean_use"
                  }
               },
               "mode" : "button",
               "path" : "/user/hand/right/input/grip"
            },
            {
               "inputs" : {
                  "click" : {
                     "output" : "/actions/main/in/boolean_reload"
                  }
               },
               "mode" : "button",
               "path" : "/user/hand/left/input/grip"
            },
            {
               "inputs" : {
                  "pull" : {
                     "output" : "/actions/main/in/vector1_primaryfire"
                  }
               },
               "mode" : "trigger",
               "path" : "/user/hand/right/input/trigger"
            },
            {
               "inputs" : {
                  "click" : {
                     "output" : "/actions/main/in/boolean_primaryfire"
                  }
               },
               "mode" : "button",
               "path" : "/user/hand/right/input/trigger"
            },
            {
               "inputs" : {
                  "click" : {
                     "output" : "/actions/main/in/boolean_left_pickup"
                  }
               },
               "mode" : "button",
               "path" : "/user/hand/left/input/trigger"
            },
            {
               "inputs" : {
                  "click" : {
                     "output" : "/actions/main/in/boolean_sprint"
                  }
               },
               "mode" : "button",
               "path" : "/user/hand/left/input/grip"
            },
            {
               "inputs" : {
                  "click" : {
                     "output" : "/actions/main/in/boolean_right_pickup"
                  }
               },
               "mode" : "button",
               "path" : "/user/hand/right/input/trigger"
            },
            {
               "inputs" : {
                  "position" : {
                     "output" : "/actions/main/in/vector2_smoothturn"
                  }
               },
               "mode" : "trackpad",
               "parameters" : {
                  "deadzone_pct" : "70"
               },
               "path" : "/user/hand/right/input/trackpad"
            }
         ]
      }
   },
   "category" : "steamvr_input",
   "controller_type" : "vive_controller",
   "description" : "default vrmod bindings",
   "name" : "default vrmod bindings",
   "options" : {},
   "simulated_actions" : []
}

]]

--##############################################################################
--##############################################################################
--##############################################################################
--##############################################################################
--##############################################################################

session.bindings_knuckles = [[
{
   "action_manifest_version" : 0,
   "alias_info" : {},
   "app_key" : "system.generated.gmod.exe",
   "bindings" : {
      "/actions/base" : {
         "chords" : [],
         "haptics" : [
            {
               "output" : "/actions/base/out/vibration_left",
               "path" : "/user/hand/left/output/haptic"
            },
            {
               "output" : "/actions/base/out/vibration_right",
               "path" : "/user/hand/right/output/haptic"
            }
         ],
         "poses" : [
            {
               "output" : "/actions/base/in/pose_lefthand",
               "path" : "/user/hand/left/pose/raw"
            },
            {
               "output" : "/actions/base/in/pose_righthand",
               "path" : "/user/hand/right/pose/raw"
            }
         ],
         "skeleton" : [
            {
               "output" : "/actions/base/in/skeleton_lefthand",
               "path" : "/user/hand/left/input/skeleton/left"
            },
            {
               "output" : "/actions/base/in/skeleton_righthand",
               "path" : "/user/hand/right/input/skeleton/right"
            }
         ],
         "sources" : []
      },
      "/actions/driving" : {
         "sources" : [
            {
               "inputs" : {
                  "click" : {
                     "output" : "/actions/driving/in/boolean_mute"
                  }
               },
               "mode" : "button",
               "path" : "/user/hand/left/input/a"
            },
            {
               "inputs" : {
                  "click" : {
                     "output" : "/actions/driving/in/boolean_spawnmenu"
                  }
               },
               "mode" : "button",
               "path" : "/user/hand/right/input/thumbstick"
            },
            {
               "inputs" : {
                  "click" : {
                     "output" : "/actions/driving/in/boolean_turbo"
                  },
                  "pull" : {
                     "output" : "/actions/driving/in/vector1_forward"
                  }
               },
               "mode" : "trigger",
               "path" : "/user/hand/right/input/trigger"
            },
            {
               "inputs" : {
                  "pull" : {
                     "output" : "/actions/driving/in/vector1_reverse"
                  }
               },
               "mode" : "trigger",
               "path" : "/user/hand/left/input/trigger"
            },
            {
               "inputs" : {
                  "position" : {
                     "output" : "/actions/driving/in/vector2_steer"
                  }
               },
               "mode" : "joystick",
               "path" : "/user/hand/left/input/thumbstick"
            },
            {
               "inputs" : {
                  "click" : {
                     "output" : "/actions/driving/in/boolean_turret"
                  }
               },
               "mode" : "button",
               "path" : "/user/hand/right/input/b"
            },
            {
               "inputs" : {
                  "click" : {
                     "output" : "/actions/driving/in/boolean_handbrake"
                  }
               },
               "mode" : "button",
               "path" : "/user/hand/right/input/a"
            },
            {
               "inputs" : {
                  "click" : {
                     "output" : "/actions/driving/in/boolean_exit"
                  }
               },
               "mode" : "button",
               "path" : "/user/hand/left/input/b"
            }
         ]
      },
      "/actions/main" : {
         "sources" : [
            {
               "inputs" : {
                  "click" : {
                     "output" : "/actions/main/in/boolean_left_primaryfire"
                  }
               },
               "mode" : "button",
               "path" : "/user/hand/left/input/trigger"
            },
            {
               "inputs" : {
                  "click" : {
                     "output" : "/actions/main/in/boolean_primaryfire"
                  }
               },
               "mode" : "button",
               "path" : "/user/hand/right/input/trigger"
            },
            {
               "inputs" : {
                  "pull" : {
                     "output" : "/actions/main/in/vector1_primaryfire"
                  }
               },
               "mode" : "trigger",
               "path" : "/user/hand/right/input/trigger"
            },
            {
               "inputs" : {
                  "click" : {
                     "output" : "/actions/main/in/boolean_changeweapon"
                  }
               },
               "mode" : "button",
               "parameters" : {
                  "force_input" : "force",
                  "click_activate_threshold" : "0.08",
                  "click_deactivate_threshold" : "0.04"
               },
               "path" : "/user/hand/right/input/trackpad"
            },
            {
               "inputs" : {
                  "east" : {
                     "output" : "/actions/main/in/boolean_turnright"
                  },
                  "north" : {
                     "output" : "/actions/main/in/boolean_secondaryfire"
                  },
                  "south" : {
                     "output" : "/actions/main/in/boolean_flashlight"
                  },
                  "west" : {
                     "output" : "/actions/main/in/boolean_turnleft"
                  }
               },
               "mode" : "dpad",
               "parameters" : {
	       "deadzone_pct" : "90",
                  "overlap_pct" : "0",
                  "sub_mode" : "touch"
               },
               "path" : "/user/hand/right/input/thumbstick"
            },
            {
               "inputs" : {
                  "click" : {
                     "output" : "/actions/main/in/boolean_spawnmenu"
                  }
               },
               "mode" : "button",
               "path" : "/user/hand/right/input/b"
            },
            {
               "inputs" : {
                  "click" : {
                     "output" : "/actions/main/in/boolean_jump"
                  }
               },
               "mode" : "button",
               "path" : "/user/hand/right/input/a"
            },
            {
               "inputs" : {
                  "click" : {
                     "output" : "/actions/main/in/boolean_right_pickup"
                  }
               },
               "mode" : "button",
               "parameters" : {
                  "force_input" : "force",
                  "click_activate_threshold" : "0.3",
                  "click_deactivate_threshold" : "0.12"
               },
               "path" : "/user/hand/right/input/grip"
            },
            {
               "inputs" : {
                  "click" : {
                     "output" : "/actions/main/in/boolean_use"
                  }
               },
               "mode" : "button",
               "parameters" : {
                  "force_input" : "force",
                  "click_activate_threshold" : "0.3",
                  "click_deactivate_threshold" : "0.12",
                  "haptic_amplitude" : "0"
               },
               "path" : "/user/hand/right/input/grip"
            },
            {
               "inputs" : {
                  "click" : {
                     "output" : "/actions/main/in/boolean_chat"
                  }
               },
               "mode" : "button",
               "path" : "/user/hand/left/input/trackpad"
            },
            {
               "inputs" : {
                  "position" : {
                     "output" : "/actions/main/in/vector2_walkdirection"
                  }
               },
               "mode" : "joystick",
               "parameters" : {
                  "deadzone_pct" : "10"
               },
               "path" : "/user/hand/left/input/thumbstick"
            },
            {
               "inputs" : {
                  "click" : {
                     "output" : "/actions/main/in/boolean_walk"
                  }
               },
               "mode" : "button",
               "parameters" : {
                  "click_activate_threshold" : "0.1",
                  "click_deactivate_threshold" : "0.05",
                  "force_input" : "position",
                  "haptic_amplitude" : "0"
               },
               "path" : "/user/hand/left/input/thumbstick"
            },
            {
               "inputs" : {
                  "click" : {
                     "output" : "/actions/main/in/boolean_left_pickup"
                  }
               },
               "mode" : "button",
               "parameters" : {
                  "force_input" : "force",
                  "click_activate_threshold" : "0.3",
                  "click_deactivate_threshold" : "0.12"
               },
               "path" : "/user/hand/left/input/grip"
            },
            {
               "inputs" : {
                  "click" : {
                     "output" : "/actions/main/in/boolean_use"
                  }
               },
               "mode" : "button",
               "parameters" : {
                  "force_input" : "force",
                  "click_activate_threshold" : "0.3",
                  "click_deactivate_threshold" : "0.12",
                  "haptic_amplitude" : "0"
               },
               "path" : "/user/hand/left/input/grip"
            },
            {
               "inputs" : {
                  "click" : {
                     "output" : "/actions/main/in/boolean_sprint"
                  }
               },
               "mode" : "button",
               "path" : "/user/hand/left/input/thumbstick"
            },
            {
               "inputs" : {
                  "click" : {
                     "output" : "/actions/main/in/boolean_reload"
                  }
               },
               "mode" : "button",
               "path" : "/user/hand/left/input/b"
            },
            {
               "inputs" : {
                  "click" : {
                     "output" : "/actions/main/in/boolean_mute"
                  }
               },
               "mode" : "button",
               "path" : "/user/hand/left/input/a"
            },
            {
               "inputs" : {
                  "position" : {
                     "output" : "/actions/main/in/vector2_smoothturn"
                  }
               },
               "mode" : "joystick",
               "parameters" : {
                  "deadzone_pct" : "10"
               },
               "path" : "/user/hand/right/input/thumbstick"
            }
         ]
      }
   },
   "category" : "steamvr_input",
   "controller_type" : "knuckles",
   "description" : "default vrmod bindings",
   "name" : "default vrmod bindings",
   "options" : {},
   "simulated_actions" : []
}
]]

--##############################################################################
--##############################################################################
--##############################################################################
--##############################################################################
--##############################################################################

session.bindings_cosmos = [[

{
   "action_manifest_version" : 0,
   "alias_info" : {},
   "app_key" : "system.generated.gmod.exe",
   "bindings" : {
      "/actions/base" : {
         "chords" : [],
         "haptics" : [
            {
               "output" : "/actions/base/out/vibration_left",
               "path" : "/user/hand/left/output/haptic"
            },
            {
               "output" : "/actions/base/out/vibration_right",
               "path" : "/user/hand/right/output/haptic"
            }
         ],
         "poses" : [
            {
               "output" : "/actions/base/in/pose_lefthand",
               "path" : "/user/hand/left/pose/raw"
            },
            {
               "output" : "/actions/base/in/pose_righthand",
               "path" : "/user/hand/right/pose/raw"
            }
         ],
         "skeleton" : [
            {
               "output" : "/actions/base/in/skeleton_lefthand",
               "path" : "/user/hand/left/input/skeleton/left"
            },
            {
               "output" : "/actions/base/in/skeleton_righthand",
               "path" : "/user/hand/right/input/skeleton/right"
            }
         ],
         "sources" : []
      },
      "/actions/driving" : {
         "sources" : [
            {
               "inputs" : {
                  "click" : {
                     "output" : "/actions/driving/in/boolean_mute"
                  }
               },
               "mode" : "button",
               "path" : "/user/hand/left/input/x"
            },
            {
               "inputs" : {
                  "click" : {
                     "output" : "/actions/driving/in/boolean_spawnmenu"
                  }
               },
               "mode" : "button",
               "path" : "/user/hand/right/input/joystick"
            },
            {
               "inputs" : {
                  "pull" : {
                     "output" : "/actions/driving/in/vector1_forward"
                  }
               },
               "mode" : "trigger",
               "path" : "/user/hand/right/input/trigger"
            },
            {
               "inputs" : {
                  "pull" : {
                     "output" : "/actions/driving/in/vector1_reverse"
                  }
               },
               "mode" : "trigger",
               "path" : "/user/hand/left/input/trigger"
            },
            {
               "inputs" : {
                  "click" : {
                     "output" : "/actions/driving/in/boolean_turret"
                  }
               },
               "mode" : "button",
               "path" : "/user/hand/right/input/grip"
            },
            {
               "inputs" : {
                  "position" : {
                     "output" : "/actions/driving/in/vector2_steer"
                  }
               },
               "mode" : "joystick",
               "path" : "/user/hand/left/input/joystick"
            },
            {
               "inputs" : {
                  "click" : {
                     "output" : "/actions/driving/in/boolean_turbo"
                  }
               },
               "mode" : "button",
               "path" : "/user/hand/right/input/b"
            },
            {
               "inputs" : {
                  "click" : {
                     "output" : "/actions/driving/in/boolean_handbrake"
                  }
               },
               "mode" : "button",
               "path" : "/user/hand/right/input/a"
            },
            {
               "inputs" : {
                  "click" : {
                     "output" : "/actions/driving/in/boolean_exit"
                  }
               },
               "mode" : "button",
               "path" : "/user/hand/left/input/y"
            }
         ]
      },
      "/actions/main" : {
         "sources" : [
            {
               "inputs" : {
                  "click" : {
                     "output" : "/actions/main/in/boolean_left_primaryfire"
                  }
               },
               "mode" : "button",
               "path" : "/user/hand/left/input/trigger"
            },
            {
               "inputs" : {
                  "click" : {
                     "output" : "/actions/main/in/boolean_sprint"
                  },
                  "position" : {
                     "output" : "/actions/main/in/vector2_walkdirection"
                  }
               },
               "mode" : "joystick",
               "parameters" : {
                  "deadzone_pct" : "10"
               },
               "path" : "/user/hand/left/input/joystick"
            },
            {
               "inputs" : {
                  "click" : {
                     "output" : "/actions/main/in/boolean_left_pickup"
                  }
               },
               "mode" : "button",
               "path" : "/user/hand/left/input/grip"
            },
            {
               "inputs" : {
                  "click" : {
                     "output" : "/actions/main/in/boolean_use"
                  }
               },
               "mode" : "button",
               "path" : "/user/hand/left/input/grip"
            },
            {
               "inputs" : {
                  "click" : {
                     "output" : "/actions/main/in/boolean_walk"
                  }
               },
               "mode" : "button",
               "parameters" : {
                  "click_activate_threshold" : "0.1",
                  "click_deactivate_threshold" : "0.05",
                  "force_input" : "position"
               },
               "path" : "/user/hand/left/input/joystick"
            },
            {
               "inputs" : {
                  "click" : {
                     "output" : "/actions/main/in/boolean_primaryfire"
                  }
               },
               "mode" : "button",
               "path" : "/user/hand/right/input/trigger"
            },
            {
               "inputs" : {
                  "pull" : {
                     "output" : "/actions/main/in/vector1_primaryfire"
                  }
               },
               "mode" : "trigger",
               "path" : "/user/hand/right/input/trigger"
            },
            {
               "inputs" : {
                  "east" : {
                     "output" : "/actions/main/in/boolean_turnright"
                  },
                  "north" : {
                     "output" : "/actions/main/in/boolean_secondaryfire"
                  },
                  "south" : {
                     "output" : "/actions/main/in/boolean_flashlight"
                  },
                  "west" : {
                     "output" : "/actions/main/in/boolean_turnleft"
                  }
               },
               "mode" : "dpad",
               "parameters" : {
                  "deadzone_pct" : "90",
                  "overlap_pct" : "0",
                  "sub_mode" : "touch"
               },
               "path" : "/user/hand/right/input/joystick"
            },
            {
               "inputs" : {
                  "click" : {
                     "output" : "/actions/main/in/boolean_spawnmenu"
                  }
               },
               "mode" : "button",
               "path" : "/user/hand/right/input/b"
            },
            {
               "inputs" : {
                  "click" : {
                     "output" : "/actions/main/in/boolean_jump"
                  }
               },
               "mode" : "button",
               "path" : "/user/hand/right/input/a"
            },
            {
               "inputs" : {
                  "click" : {
                     "output" : "/actions/main/in/boolean_right_pickup"
                  }
               },
               "mode" : "button",
               "path" : "/user/hand/right/input/grip"
            },
            {
               "inputs" : {
                  "click" : {
                     "output" : "/actions/main/in/boolean_use"
                  }
               },
               "mode" : "button",
               "path" : "/user/hand/right/input/grip"
            },
            {
               "inputs" : {
                  "click" : {
                     "output" : "/actions/main/in/boolean_changeweapon"
                  }
               },
               "mode" : "button",
               "path" : "/user/hand/right/input/joystick"
            },
            {
               "inputs" : {
                  "click" : {
                     "output" : "/actions/main/in/boolean_reload"
                  }
               },
               "mode" : "button",
               "path" : "/user/hand/left/input/trigger"
            },
            {
               "inputs" : {
                  "click" : {
                     "output" : "/actions/main/in/boolean_chat"
                  }
               },
               "mode" : "button",
               "path" : "/user/hand/left/input/y"
            },
            {
               "inputs" : {
                  "click" : {
                     "output" : "/actions/main/in/boolean_mute"
                  }
               },
               "mode" : "button",
               "path" : "/user/hand/left/input/x"
            },
            {
               "inputs" : {
                  "position" : {
                     "output" : "/actions/main/in/vector2_smoothturn"
                  }
               },
               "mode" : "joystick",
               "parameters" : {
                  "deadzone_pct" : "10"
               },
               "path" : "/user/hand/right/input/joystick"
            }
         ]
      }
   },
   "category" : "steamvr_input",
   "controller_type" : "vive_cosmos_controller",
   "description" : "default vrmod bindings",
   "name" : "default vrmod bindings",
   "options" : {},
   "simulated_actions" : []
}
]]

--##############################################################################
--##############################################################################
--##############################################################################
--##############################################################################
--##############################################################################

session.bindings_vive_tracker_left_foot = [[
{
   "action_manifest_version" : 0,
   "alias_info" : {},
   "app_key" : "system.generated.gmod.exe",
   "bindings" : {
      "/actions/base" : {
         "chords" : [],
         
         "poses" : [
            {
               "output" : "/actions/base/in/pose_leftfoot",
               "path" : "/user/foot/left/pose/raw"
            }
         ],
        
         "sources" : []
      }
      
   },
   "category" : "steamvr_input",
   "controller_type" : "vive_tracker_left_foot",
   "description" : "default vrmod bindings",
   "name" : "default vrmod bindings",
   "options" : {},
   "simulated_actions" : []
}
]]

session.bindings_vive_tracker_right_foot = [[
{
   "action_manifest_version" : 0,
   "alias_info" : {},
   "app_key" : "system.generated.gmod.exe",
   "bindings" : {
      "/actions/base" : {
         "chords" : [],
         
         "poses" : [
            {
               "output" : "/actions/base/in/pose_rightfoot",
               "path" : "/user/foot/right/pose/raw"
            }
         ],
        
         "sources" : []
      }
      
   },
   "category" : "steamvr_input",
   "controller_type" : "vive_tracker_right_foot",
   "description" : "default vrmod bindings",
   "name" : "default vrmod bindings",
   "options" : {},
   "simulated_actions" : []
}
]]

session.bindings_vive_tracker_waist = [[
{
   "action_manifest_version" : 0,
   "alias_info" : {},
   "app_key" : "system.generated.gmod.exe",
   "bindings" : {
      "/actions/base" : {
         "chords" : [],
         
         "poses" : [
            {
               "output" : "/actions/base/in/pose_waist",
               "path" : "/user/waist/pose/raw"
            }
         ],
        
         "sources" : []
      }
      
   },
   "category" : "steamvr_input",
   "controller_type" : "vive_tracker_waist",
   "description" : "default vrmod bindings",
   "name" : "default vrmod bindings",
   "options" : {},
   "simulated_actions" : []
}
]]

--##############################################################################
--##############################################################################
--##############################################################################
--##############################################################################
--##############################################################################

--the action manifest with the custom actions of the player added
function session.WriteActionManifest(customActions)
	local pos = 0
	while true do
		local newPos = string.find(session.action_manifest,"\"type\":",pos+1)
		if not newPos then
			pos = string.find(session.action_manifest,"}",pos)
			break
		end
		pos = newPos
	end
	local firstPart, lastPart = string.sub(session.action_manifest,1,pos), string.sub(session.action_manifest,pos+1)
	for i = 1, #customActions do
		firstPart = firstPart.. ",\n		{\n			\"name\": \"".. "/actions/".. ((customActions[i].driving or customActions[i][4] == "1") and "driving" or "main") .."/in/"..customActions[i][1].."\",\n			\"type\": \"boolean\"\n		}"
	end
	file.Write("vrmod/vrmod_action_manifest.txt",firstPart..lastPart)
end

local function WriteBindingFiles()
	if not file.Exists("vrmod","DATA") then
		file.CreateDir("vrmod")
	end
	session.WriteActionManifest(util.JSONToTable(file.Read("vrmod/vrmod_custom_actions.txt") or "[]") or {})
	file.Write("vrmod/vrmod_bindings_holographic_controller.txt",session.bindings_holographic)
	file.Write("vrmod/vrmod_bindings_oculus_touch.txt",session.bindings_touch)
	file.Write("vrmod/vrmod_bindings_vive_controller.txt",session.bindings_vive)
	file.Write("vrmod/vrmod_bindings_knuckles.txt",session.bindings_knuckles)
	file.Write("vrmod/vrmod_bindings_vive_cosmos_controller.txt",session.bindings_cosmos)
	file.Write("vrmod/vrmod_bindings_vive_tracker_left_foot.txt",session.bindings_vive_tracker_left_foot)
	file.Write("vrmod/vrmod_bindings_vive_tracker_right_foot.txt",session.bindings_vive_tracker_right_foot)
	file.Write("vrmod/vrmod_bindings_vive_tracker_waist.txt",session.bindings_vive_tracker_waist)
end

--SteamVR keeps the bindings of every player per application. As steam.app.4000 an old binding somebody made for another
--version of vrmod would hide the default ones, so vrmod is an application of its own, with a name and a picture.
--The old bindings stay where they are, "vrmod_own_app 0" goes back to them.
--The hook VRMod_AppIdentity can return another table like this one, or false to stay steam.app.4000.
local cv_ownApp = CreateClientConVar("vrmod_own_app", "1", true, false, "Be an application of its own in SteamVR, with its own controller bindings", 0, 1)
local identity = {
	key = "metastruct.vrmod",
	name = "Garry's Mod VR",
	image = "https://shared.steamstatic.com/store_item_assets/steam/apps/4000/header.jpg",
}

function session.SetApplicationKey()
	if not VRMOD_SetApplicationKey or not cv_ownApp:GetBool() then return end --older modules don't have it
	local app = hook.Run("VRMod_AppIdentity", table.Copy(identity))
	if app == false then return end
	if not istable(app) then app = identity end
	file.Write("vrmod/vrmod_app.json", util.TableToJSON({
		source = "builtin",
		applications = {{
			app_key = app.key,
			launch_type = "url",
			url = "steam://launch/4000",
			image_path = app.image,
			strings = { en_us = { name = app.name } },
		}},
	}, true))
	local ok, err = VRMOD_SetApplicationKey("vrmod/vrmod_app.json", app.key)
	if not ok then
		print("VRMod: SteamVR did not accept the application "..app.key.." ("..tostring(err).."), using the bindings of Garry's Mod")
	end
end

--raise the number below after every change of the bindings, otherwise they never reach the disk
local cv_bindingVersion = CreateClientConVar("vrmod_bindingversion", "0", true, false)
if cv_bindingVersion:GetInt() ~= 20 then --not just older, other versions of vrmod use the same convar and files
	cv_bindingVersion:SetInt(20)
	WriteBindingFiles()
end

hook.Add("VRMod_Reset","vrmod_reset_bindings",function()
	WriteBindingFiles()
end)

