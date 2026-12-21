#!/usr/bin/env bash
# Build the private audio toolchain outside the repository.
#
# It installs nothing system-wide. Everything goes into one folder, by
# default ~/.local/share/three-lanterns-toolchain/audio (override with
# LANTERN_AUDIO_TOOLCHAIN):
#   mamba/       a micromamba binary and its package cache
#   env/         Python 3.12, FluidSynth, libsndfile and the Python libraries
#   soundfont/   MuseScore_General.sf2 (MIT licence) and its licence files
#   cache/       rendered stems, reused when a part has not changed
#
# The script is safe to rerun. It verifies the soundfont's SHA-256, because
# a different soundfont version would change the sound of every asset.
set -euo pipefail

root="${LANTERN_AUDIO_TOOLCHAIN:-$HOME/.local/share/three-lanterns-toolchain/audio}"
sf_url="https://ftp.osuosl.org/pub/musescore/soundfont/MuseScore_General"
sf_sha256="ee51d2c4b1525e70f19a45909c4fd7a2e26d91d115fa89dbf5a6bc413d8b9bf3"

mkdir -p "$root/mamba" "$root/soundfont"

if [ ! -x "$root/mamba/bin/micromamba" ]; then
  arch="$(uname -m)"; [ "$arch" = "x86_64" ] && plat="osx-64" || plat="osx-arm64"
  [ "$(uname -s)" = "Linux" ] && plat="linux-64"
  curl -sSL "https://micro.mamba.pm/api/micromamba/$plat/latest" | tar -xj -C "$root/mamba" bin/micromamba
fi

if [ ! -x "$root/env/bin/fluidsynth" ]; then
  MAMBA_ROOT_PREFIX="$root/mamba/root" "$root/mamba/bin/micromamba" create -y -p "$root/env" \
    -c conda-forge python=3.12 numpy=2.5 scipy=1.18 fluidsynth=2.6.4 libsndfile=1.2.2 \
    pysoundfile=0.14.0 mido=1.3.3 matplotlib-base pip
  "$root/env/bin/pip" install pyloudnorm==0.2.0
fi

cd "$root/soundfont"
for f in MuseScore_General_License.md MuseScore_General_Readme.md MuseScore_General_Sample_Sources.csv VERSION; do
  [ -f "$f" ] || curl -sSfO "$sf_url/$f"
done
[ -f MuseScore_General.sf2 ] || curl -sSfO "$sf_url/MuseScore_General.sf2"
echo "$sf_sha256  MuseScore_General.sf2" | shasum -a 256 -c -

echo "Toolchain ready in $root"
echo "Python: $root/env/bin/python"
