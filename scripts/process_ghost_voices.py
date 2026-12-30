#!/usr/bin/env python3
"""Ghost voice SFX from free CC0 sources (see CREDITS.md).

Downloads the source clips, then trims / fades / layers a pitch-down
copy under each voice (low growl under moans, roar body under screams)
and writes ogg cues into assets/audio/:
  ghost_moan1/2.ogg  walk/shadow/corpse/glimpse (wail + low drone voice)
  ghost_roar1/2.ogg  face/face_random (scream + pitch-down roar layer)
Sources (all CC0, commercial use OK, no attribution required):
  qubodup "Ghost Monster Voice Moaning & Growling" (OpenGameArt)
  ParadiseCheeseburger "Ghost Woman 1" / "Ghost Woman Scream 1" (Freesound)
  WuxiaScrub "Female high-pitched scream SFX" (OpenGameArt)
"""
import os
import subprocess
import sys
import tempfile
import urllib.request

ROOT = os.path.join(os.path.dirname(__file__), "..")
OUT = os.path.join(ROOT, "assets", "audio")
SOURCES = {
    "moans.zip": "https://opengameart.org/sites/default/files/qubodup-GhostMoans.zip",
    "screams.ogg": "https://opengameart.org/sites/default/files/screams_0.ogg",
    # Freesound CC0 clip previews (original download needs an account;
    # the preview is the same CC0 sound at 128kbps)
    "ghost_woman.mp3": "https://cdn.freesound.org/previews/884/884111_19698404-hq.mp3",
    "ghost_scream.mp3": "https://cdn.freesound.org/previews/884/884114_19698404-hq.mp3",
}


def run(cmd):
    print("+", " ".join(cmd))
    subprocess.run(cmd, check=True)


def make(src, start, dur, out, pitch=0.7, layer_db=-10, gain_db=0,
         fade_in=0.25, fade_out=0.7):
    """Trim, mix a pitch-down lowpassed layer under the voice, fade, ogg."""
    fc = (
        f"[0:a]atrim={start}:{start + dur},asetpts=PTS-STARTPTS,asplit=2[a][b];"
        f"[b]asetrate=44100*{pitch},aresample=44100,atrim=0:{dur},"
        f"lowpass=f=900,volume={layer_db}dB[low];"
        f"[a][low]amix=inputs=2:normalize=0,volume={gain_db}dB,"
        f"afade=t=in:st=0:d={fade_in},"
        f"afade=t=out:st={dur - fade_out}:d={fade_out},"
        f"alimiter=limit=0.89[out]"
    )
    run(["ffmpeg", "-y", "-v", "error", "-i", src, "-filter_complex", fc,
         "-map", "[out]", "-ac", "2", "-ar", "44100",
         "-c:a", "libvorbis", "-q:a", "5", os.path.join(OUT, out)])


def main():
    tmp = tempfile.mkdtemp(prefix="ghost-voices-")
    paths = {}
    for name, url in SOURCES.items():
        dest = os.path.join(tmp, name)
        print("download", url)
        urllib.request.urlretrieve(url, dest)
        paths[name] = dest
    run(["unzip", "-o", "-q", paths["moans.zip"], "-d", tmp])
    moan03 = os.path.join(tmp, "qubodup-GhostMoans/wav/qubodup-GhostMoan03.wav")
    # Moans: wail up front, pitch-down layer = low-frequency groan.
    make(moan03, 0.0, 3.4, "ghost_moan1.ogg", pitch=0.7, layer_db=-10, gain_db=-3)
    make(paths["ghost_woman.mp3"], 0.0, 3.2, "ghost_moan2.ogg",
         pitch=0.72, layer_db=-12, gain_db=3)
    # Roars: scream attack kept, pitch-down layer gives it a roar body.
    make(paths["ghost_scream.mp3"], 0.0, 1.9, "ghost_roar1.ogg",
         pitch=0.72, layer_db=-6, gain_db=1, fade_in=0.02, fade_out=0.5)
    make(paths["screams.ogg"], 3.44, 1.7, "ghost_roar2.ogg",
         pitch=0.75, layer_db=-7, gain_db=8, fade_in=0.02, fade_out=0.5)
    print("done ->", OUT)


if __name__ == "__main__":
    sys.exit(main())
