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


## UI Interface sound effects (CC0)

All UI interaction clips below are from **Kenney Interface Sounds**
(packaged for Godot by Calinou), released under **CC0 1.0** (public domain):
commercial use allowed, modification allowed, no attribution required.
Converted to mono Ogg Vorbis (`assets/audio/ui_*.ogg`, ~44 KB total).

| In-game file | Source clip | Author | Source |
|---|---|---|---|
| `assets/audio/ui_click.ogg` | `click_002.wav` | Kenney | https://github.com/Calinou/kenney-interface-sounds |
| `assets/audio/ui_open.ogg` | `open_001.wav` | Kenney | https://github.com/Calinou/kenney-interface-sounds |
| `assets/audio/ui_close.ogg` | `close_001.wav` | Kenney | https://github.com/Calinou/kenney-interface-sounds |
| `assets/audio/ui_confirm.ogg` | `confirmation_001.wav` | Kenney | https://github.com/Calinou/kenney-interface-sounds |
| `assets/audio/ui_error.ogg` | `error_006.wav` | Kenney | https://github.com/Calinou/kenney-interface-sounds |
| `assets/audio/ui_hover.ogg` | `tick_001.wav` | Kenney | https://github.com/Calinou/kenney-interface-sounds |

## Everything else

All other audio (BGM layers, ambience, stingers, one-shots) is
procedurally synthesized for this game (`scripts/synth_horror_bgm.py`).
The 18 ghost face photos (3 dedicated faces per pack:
`assets/images/ghost_face_<taiwan|hospital|manor|school|metro|onsen>_<1|2|3>.jpg`)
were provided by the author and post-processed — resized to width 768,
slightly darkened, edges feathered to black, JPEG quality 78
(`scripts/process_ghost_faces.py`).
