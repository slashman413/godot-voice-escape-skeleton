# Credits

## Ghost voice sound effects (CC0)

All clips below are released under **CC0 1.0** (public domain):
commercial use allowed, modification allowed, no attribution required.
They were trimmed, faded and layered with a pitch-down copy
(`scripts/process_ghost_voices.py`) before use.

| In-game file | Source clip | Author | Source |
|---|---|---|---|
| `assets/audio/ghost_moan1.ogg` | Ghost Monster Voice Moaning & Growling (qubodup-GhostMoan03) | qubodup | https://opengameart.org/content/ghost-monster-voice-moaning-growling |
| `assets/audio/ghost_moan2.ogg` | Ghost Woman 1 | ParadiseCheeseburger | https://freesound.org/s/884111/ |
| `assets/audio/ghost_roar1.ogg` | Ghost Woman Scream 1 | ParadiseCheeseburger | https://freesound.org/s/884114/ |
| `assets/audio/ghost_roar2.ogg` | Female high-pitched scream SFX | WuxiaScrub | https://opengameart.org/content/female-high-pitched-scream-sfx |

License text: https://creativecommons.org/publicdomain/zero/1.0/

Note: the two Freesound clips were taken from the site's 128 kbps
preview stream (the original download requires an account); the
preview is the same CC0 sound.

## Everything else

All other audio (BGM layers, ambience, stingers, one-shots) is
procedurally synthesized for this game (`scripts/synth_horror_bgm.py`).
The 18 ghost face photos (3 dedicated faces per pack:
`assets/images/ghost_face_<taiwan|hospital|manor|school|metro|onsen>_<1|2|3>.jpg`)
were provided by the author and post-processed — resized to width 768,
slightly darkened, edges feathered to black, JPEG quality 78
(`scripts/process_ghost_faces.py`).
