# Future work

- Mirror: it can be moved with the grip, but it is hard to rotate. Give it an easy way to turn, for example the stick of the hand that holds it, or buttons.
- Index controllers: the lighter press for the grip (0.3, let go at 0.12) and the weapon menu on the trackpad (0.08, let go at 0.04) has not been tried in the headset. Both used to need a hard press. Check that it is light enough and doesn't trigger by accident.
- Physics gun: freeze with the grip of the same hand while the trigger is held, with the new grip press. It must not press "use" as well.
- Without the right controller (battery empty) no menu can be opened or used. Let the left hand do it while the right one is gone.
- Monado: the game crashes when Monado stops while VR is running, because xrizer panics in `poll_events` when the connection is lost. Has to be fixed in xrizer.
