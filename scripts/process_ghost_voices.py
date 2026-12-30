#!/usr/bin/env python3
"""Ghost voice SFX from free CC0 sources (see CREDITS.md).

Downloads the source clips, then trims / fades / layers a pitch-down
copy under each voice (low growl under moans, roar body under screams)
and writes ogg cues into assets/audio/:
  ghost_moan1/2.ogg  walk/shadow/corpse/glimpse (wail + low drone voice)
  ghost_roar1/2.ogg  key-moment face lunges (scream + pitch-down roar layer)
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
         fade_in=0.25, fade_out=0.7, main_lowpass=0, main_pitch=1.0):
    """Trim, mix a pitch-down lowpassed layer under the voice, fade, ogg.

    main_lowpass/main_pitch tame the lead voice itself (roars: the raw
    screams sit at 2-4kHz and read as a weird high tone, so pitch the
    lead down and cut everything above ~1.8kHz)."""
    lead = "[a]"
    if main_pitch != 1.0:
        lead = f"[a]asetrate=44100*{main_pitch},aresample=44100,"
    if main_lowpass:
        lead += f"lowpass=f={main_lowpass}:poles=2,lowpass=f={main_lowpass}:poles=2,"
    lead = lead + f"atrim=0:{dur}[lead];" if lead != "[a]" else ""
    mix_in = "[lead]" if lead else "[a]"
    fc = (
        f"[0:a]atrim={start}:{start + dur},asetpts=PTS-STARTPTS,asplit=2[a][b];"
        + lead
        + f"[b]asetrate=44100*{pitch},aresample=44100,atrim=0:{dur},"
        f"lowpass=f=900,volume={layer_db}dB[low];"
        f"{mix_in}[low]amix=inputs=2:normalize=0,volume={gain_db}dB,"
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
    # Roars ONLY on face lunges (no sting). Lead scream pitched down +
    # steep 1.8kHz lowpass so no weird high tone rides on top; the
    # pitch-down layer underneath is the roar body.
    make(paths["ghost_scream.mp3"], 0.0, 1.9, "ghost_roar1.ogg",
         pitch=0.6, layer_db=-5, gain_db=2, fade_in=0.02, fade_out=0.5,
         main_lowpass=1800, main_pitch=0.85)
    make(paths["screams.ogg"], 3.44, 1.7, "ghost_roar2.ogg",
         pitch=0.62, layer_db=-5, gain_db=12, fade_in=0.02, fade_out=0.5,
         main_lowpass=1800, main_pitch=0.78)
    print("done ->", OUT)


if __name__ == "__main__":
    sys.exit(main())
