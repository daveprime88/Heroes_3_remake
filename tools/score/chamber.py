"""Play the score's existing parts through the Versilian sample libraries."""

from __future__ import annotations

import hashlib
import os
import subprocess
import sys
import tempfile
from pathlib import Path
from typing import TYPE_CHECKING

import numpy as np
import soundfile as sf

if TYPE_CHECKING:
    from engine import Part, Piece


PIANO = "Grand Piano, Kawai"
FOLK = "Folk Harp"
SOLO = "SViolinVib"
FLUTE = "FluteSusNV"
VIOLA = "ViolaEnsSusVib"
CELLO = "CelloEnsSusVib"
PLUCK = "CelloEnsPizz"

# Parts keep the names of the original score. A switch of instrument
# changes the recorded sound, leaving the pitches and tempo map intact.
DEFAULTS = dict(violins=SOLO, violins2=PIANO, violas=VIOLA, cellos=CELLO,
                basses="ContrabassSusNV", pizz="ContrabassPizz", harp="Harp",
                clarinet="ClarinetSus", bassoon="BassoonSus", oboe="OboeSusNV",
                flute=FLUTE, horns="FHornSus", tremolo="ViolinEnsTrem",
                trumpets="TrumpetSus", trombones="TromboneSus", tuba="TubaSus")
INSTRUMENTS = {
    "map": dict(violins=FLUTE, flute=SOLO, cellos=PLUCK, harp=FOLK),
    "map_2": dict(low_strings=FOLK, basses="ContrabassPizz"),
    "map_3": dict(violins=FLUTE, flute=SOLO, cellos=FOLK),
    "town": dict(waltz="ViolaEnsPizz", harp=FOLK),
    "town_2": dict(violins=FLUTE, violins2=SOLO, pizz="Harp", waltz="ViolaEnsPizz"),
    "town_3": dict(violas=PIANO, violins2=FOLK),
    "battle": dict(low_strings="CelloEnsSpic", violas="ViolaEnsSpic", violins2="ViolinEnsSusVib"),
    "battle_2": dict(low_strings="CelloEnsSpic", spiccato="ViolaEnsSpic", violins=FLUTE,
                     flute=SOLO, violins2="ViolinEnsPizz"),
    "battle_3": dict(low_strings="CelloEnsSpic", spiccato="ViolaEnsSpic", violins2="ViolinEnsSusVib"),
    "title": dict(violas=FOLK),
    "beacon": dict(harp=FOLK),
    "flotilla": dict(harp=FOLK),
}

# Offsets in dB from the matching orchestral stem. In a small group the
# piano decay needs space between the plucked notes.
TRIMS = {
    "map": dict(violins2=5, violas=-8, clarinet=-3, pizz=-2, harp=1, flute=-1,
                bassoon=-12, horns=-3, tremolo=-5),
    "map_2": dict(low_strings=0, violins2=3, violas=-4, bassoon=-3, clarinet=-3, violins=-2),
    "map_3": dict(cellos=-4, violas=-3, violins2=4, horns=-3, clarinet=-1),
    "town": dict(violins2=3, violas=-4, waltz=-1, horns=-3),
    "town_2": dict(violins2=1, pizz=-2, waltz=4, bassoon=-3),
    "town_3": dict(violins2=4, violas=3, horns=-3, harp=-2),
    "battle": dict(low_strings=1, violas=-1, horns=1),
    "battle_2": dict(spiccato=-2, violins2=4, cellos=-1),
    "battle_3": dict(spiccato=-2, bassoon=-2),
    "title": dict(violins2=2, violas=-2, harp=-1),
    "beacon": dict(violins2=2),
    "flotilla": dict(violins2=2),
}


def instrument(track: str, part: str) -> str | None:
    if track not in INSTRUMENTS:
        return None
    return INSTRUMENTS[track].get(part, DEFAULTS.get(part))


def patch_path(root: Path, name: str) -> Path:
    if name == PIANO:
        return root / "VCSL/Chordophones/Zithers/Grand Piano, Kawai.sfz"
    if name == FOLK:
        return root / "VCSL/Chordophones/Composite Chordophones/Folk Harp.sfz"
    return root / "VSCO-2-CE" / f"{name}.sfz"


def playback_path(root: Path, name: str) -> Path:
    path = patch_path(root, name)
    if name in ("ContrabassPizz", "ViolaEnsPizz", "ViolinEnsPizz"):
        return path.with_suffix(".alternate.sfz")
    return path


def substitute(part: Part, piece: Piece, reference: np.ndarray) -> np.ndarray:
    """Match the level of the dry part before the shared faders, filters and room."""
    from engine import SR, TOOLCHAIN, db, write_midi

    patch = instrument(piece.name, part.name)
    if not patch or not part.notes:
        return reference
    root = TOOLCHAIN / "chamber"
    default = root / "sfizz-1.2.3-macos/usr/local/bin/sfizz_render" if sys.platform == "darwin" else "sfizz_render"
    player = os.environ.get("SFIZZ_RENDER") or default
    with tempfile.TemporaryDirectory() as tmp:
        midi, wav = Path(tmp) / "part.mid", Path(tmp) / "part.wav"
        write_midi(part, piece, midi)
        # Repeated sfizz runs can produce different WAV files for the same input.
        # Require two matching takes before using the stem in a loop.
        seen = set()
        for _ in range(3):
            wav.unlink(missing_ok=True)
            result = subprocess.run([player, "--sfz", playback_path(root, patch), "--midi", midi,
                                     "--wav", wav, "-s", str(SR), "--use-eot"], capture_output=True)
            if result.returncode or not wav.exists():
                raise RuntimeError(f"{patch}: {result.stderr.decode()}")
            with wav.open("rb") as f:
                digest = hashlib.file_digest(f, "sha256").digest()
            if digest in seen:
                break
            seen.add(digest)
        else:
            raise RuntimeError(f"Three different renders of {piece.name}/{part.name} from {patch}")
        audio, rate = sf.read(wav, always_2d=True)
    if rate != SR or audio.shape[1] != 2 or np.abs(audio).max() >= 0.999:
        raise ValueError(f"Invalid or clipped {piece.name}/{part.name} from {patch}")
    # sfizz_render 1.2.3 writes digital silence as -1 in signed 16-bit PCM.
    # Remove that offset before measuring quiet parts or folding the release.
    audio += 1 / 32768
    level = np.std(audio)
    if level < 1e-7:
        raise ValueError(f"Silent {piece.name}/{part.name} from {patch}")
    gain = db(TRIMS[piece.name].get(part.name, 0)) * np.std(reference) / level
    return audio * gain
