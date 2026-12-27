# Voice Escape Skeleton (Godot 4)

A clean, modular, data-driven Godot 4.3+ starter architecture for a **co-op realistic photo escape-room horror game** with **local Speech-to-Text (STT)** chanting and taboo-word mechanics.

## Architecture Principles

1. **Data-Driven Content (`data/`)**: Rooms (`RoomData`), spells (`SpellData`), and taboo curses (`TabooData`) are `.tres` Resources. Adding new chapters never touches core networking or voice code.
2. **Host-Authoritative State (`autoload/GameState.gd`)**: Clients only send lightweight intents (`send_voice_spell_intent`, `send_taboo_intent`). Only the Host evaluates rituals and broadcasts state flags.
3. **Local STT & Swappable Backends (`core/voice/`)**: Each client runs speech recognition locally and only transmits matched event IDs over RPC. Subclass `STTProvider` to plug in **Vosk** (streaming) or **whisper.cpp** (GDExtension) without touching gameplay scripts.
4. **Decoupled Signal Bus (`autoload/EventBus.gd`)**: UI, rooms, voice, and networking communicate exclusively through signals.

## Quick Local Dual-Window Test (Godot 4.3+)

1. Open `project.godot` in Godot 4.3+.
2. Go to **Debug → Customize Run Instances** and enable **2 instances**.
3. Press **F5**:
   - In Window 1, click **Host (127.0.0.1:7777)**.
   - In Window 2, click **Join Localhost**.
   - Click **Cast Part 1** in Window 1, then within 6 seconds click **Cast Part 2** in Window 2 → both windows unlock the door (`Door State: UNLOCKED`).
   - Click **Say Taboo** in either window → both windows sync the sanity penalty.

## Push to Your GitHub Repo

```bash
cd godot-voice-escape-skeleton
git init -b main
git add .
git commit -m "chore: bootstrap modular Godot 4 multiplayer + local STT skeleton"

# Using GitHub CLI (create private repo and push in one step):
gh repo create godot-voice-escape-skeleton --private --source=. --remote=origin --push
```
