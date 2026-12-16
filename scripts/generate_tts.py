#!/usr/bin/env python3
"""
Generate Korean TTS audio per subtitle line using ElevenLabs (when ELEVENLABS_API_KEY is set)
or edge-tts (fallback), measure exact durations with ffprobe, and emit a frame-accurate JSON manifest for Remotion.

Usage:
  .venv/bin/python scripts/generate_tts.py <scenes.json> <audio_out_dir> <manifest_out.json> [--keep-existing] [--provider auto|elevenlabs|edge]
  .venv/bin/python scripts/generate_tts.py --list-voices
"""
import asyncio
import json
import math
import os
import subprocess
import sys
import urllib.error
import urllib.request
from pathlib import Path


def load_dotenv(env_path: Path = Path(".env")) -> None:
    if not env_path.exists():
        return
    for raw in env_path.read_text(encoding="utf-8").splitlines():
        line = raw.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        k, v = line.split("=", 1)
        os.environ.setdefault(k.strip(), v.strip().strip('"').strip("'"))


def get_duration_sec(audio_path: Path) -> float:
    cmd = [
        "ffprobe",
        "-v", "error",
        "-show_entries", "format=duration",
        "-of", "default=noprint_wrappers=1:nokey=1",
        str(audio_path),
    ]
    out = subprocess.check_output(cmd, text=True).strip()
    return float(out)


def list_elevenlabs_voices(api_key: str) -> None:
    req = urllib.request.Request(
        "https://api.elevenlabs.io/v1/voices",
        headers={"xi-api-key": api_key, "Accept": "application/json"},
    )
    with urllib.request.urlopen(req, timeout=20) as resp:
        data = json.loads(resp.read().decode("utf-8"))
    print(f"Found {len(data.get('voices', []))} ElevenLabs voices:\n")
    for v in data.get("voices", []):
        labels = v.get("labels", {})
        desc = ", ".join(f"{k}={val}" for k, val in labels.items() if val)
        print(f"  {v['voice_id']}  |  {v['name']:<22}  |  {desc}")


def synth_elevenlabs(text: str, out_path: Path, api_key: str, voice_id: str, model_id: str) -> None:
    url = f"https://api.elevenlabs.io/v1/text-to-speech/{voice_id}?output_format=mp3_44100_128"
    payload = json.dumps({
        "text": text,
        "model_id": model_id,
        "voice_settings": {
            "stability": 0.45,
            "similarity_boost": 0.78,
            "style": 0.15,
            "use_speaker_boost": True,
        },
    }).encode("utf-8")

    req = urllib.request.Request(
        url,
        data=payload,
        method="POST",
        headers={
            "xi-api-key": api_key,
            "Content-Type": "application/json",
            "Accept": "audio/mpeg",
        },
    )
    try:
        with urllib.request.urlopen(req, timeout=30) as resp:
            out_path.write_bytes(resp.read())
    except urllib.error.HTTPError as e:
        body = e.read().decode("utf-8", errors="ignore")
        raise RuntimeError(f"ElevenLabs API error {e.code}: {body}") from e


async def synth_edge(text: str, voice: str, rate: str, out_path: Path) -> None:
    import edge_tts
    communicate = edge_tts.Communicate(text=text, voice=voice, rate=rate)
    await communicate.save(str(out_path))


async def main() -> None:
    load_dotenv()

    if "--list-voices" in sys.argv:
        api_key = os.environ.get("ELEVENLABS_API_KEY", "").strip()
        if not api_key:
            print("Error: ELEVENLABS_API_KEY is not set in environment or .env")
            sys.exit(1)
        list_elevenlabs_voices(api_key)
        return

    if len(sys.argv) < 4:
        print("Usage: generate_tts.py <scenes.json> <audio_out_dir> <manifest_out.json> [--keep-existing] [--provider auto|elevenlabs|edge]")
        sys.exit(1)

    scenes_path = Path(sys.argv[1])
    audio_dir = Path(sys.argv[2])
    manifest_path = Path(sys.argv[3])
    flags = sys.argv[4:]
    keep_existing = "--keep-existing" in flags

    provider = "auto"
    if "--provider" in flags:
        idx = flags.index("--provider")
        if idx + 1 < len(flags):
            provider = flags[idx + 1]

    api_key = os.environ.get("ELEVENLABS_API_KEY", "").strip()
    if provider == "auto":
        provider = "elevenlabs" if api_key else "edge"

    if provider == "elevenlabs" and not api_key:
        print("Error: --provider elevenlabs requested, but ELEVENLABS_API_KEY is missing in .env or environment.")
        sys.exit(1)

    config = json.loads(scenes_path.read_text(encoding="utf-8"))
    edge_voice = config.get("voice", "ko-KR-InJoonNeural")
    edge_rate = config.get("rate", "+8%")
    el_voice_id = os.environ.get("ELEVENLABS_VOICE_ID") or config.get("elevenlabs_voice_id") or "nPczCjzI2devNBz1zQrb"  # Brian (deep documentary narrator)
    el_model_id = os.environ.get("ELEVENLABS_MODEL_ID") or config.get("elevenlabs_model_id") or "eleven_multilingual_v2"
    fps = int(config.get("fps", 30))
    gap_frames = 5

    print(f"TTS Provider: {provider}" + (f" (voice={el_voice_id}, model={el_model_id})" if provider == "elevenlabs" else f" (voice={edge_voice})"))

    audio_dir.mkdir(parents=True, exist_ok=True)
    manifest_path.parent.mkdir(parents=True, exist_ok=True)

    current_frame = 0
    manifest_scenes = []

    for s_idx, scene in enumerate(config["scenes"], start=1):
        scene_start = current_frame
        manifest_lines = []

        for l_idx, raw_line in enumerate(scene["lines"], start=1):
            if isinstance(raw_line, str):
                text = raw_line
                line_chunks = None
                line_broll = None
                line_mode = "overlay"
            else:
                text = raw_line["text"]
                line_chunks = raw_line.get("chunks")
                line_broll = raw_line.get("broll")
                line_mode = raw_line.get("mode", "overlay")

            filename = f"s{s_idx:02d}_l{l_idx:02d}.mp3"
            out_file = audio_dir / filename
            if not (keep_existing and out_file.exists()):
                print(f"[{provider.upper()}] {filename}: {text[:38]}...")
                if provider == "elevenlabs":
                    synth_elevenlabs(text, out_file, api_key, el_voice_id, el_model_id)
                else:
                    await synth_edge(text, edge_voice, edge_rate, out_file)
            else:
                print(f"[KEEP] {filename}")

            dur_sec = get_duration_sec(out_file)
            dur_frames = max(15, math.ceil(dur_sec * fps))

            rel_audio = out_file.relative_to(Path("public")).as_posix()
            manifest_lines.append({
                "text": text,
                "chunks": line_chunks,
                "audio": rel_audio,
                "broll": line_broll,
                "mode": line_mode,
                "startFrame": current_frame,
                "durationInFrames": dur_frames,
                "durationSec": round(dur_sec, 3),
            })
            current_frame += dur_frames + gap_frames

        scene_dur = current_frame - scene_start
        manifest_scenes.append({
            "id": scene["id"],
            "visual": scene["visual"],
            "kicker": scene["kicker"],
            "headline": scene["headline"],
            "accent": scene["accent"],
            "broll": scene.get("broll"),
            "startFrame": scene_start,
            "durationInFrames": scene_dur,
            "lines": manifest_lines,
        })

    total_frames = current_frame + fps

    manifest = {
        "id": config["id"],
        "title": config["title"],
        "fps": fps,
        "width": 1080,
        "height": 1920,
        "totalFrames": total_frames,
        "totalDurationSec": round(total_frames / fps, 2),
        "scenes": manifest_scenes,
    }
    manifest_path.write_text(json.dumps(manifest, ensure_ascii=False, indent=2), encoding="utf-8")
    print(f"\nDone! Total duration: {manifest['totalDurationSec']}s ({total_frames} frames) -> {manifest_path}")


if __name__ == "__main__":
    asyncio.run(main())
