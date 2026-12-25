#!/bin/zsh
# Rebuilds every model and texture. The results are already in Assets/, so you only need this to change them.
# SB_SCRATCH must hold: bl.sh (written below), human/b/human-base-meshes-bundle-v1.4.1 (Blender Studio), tex/ (Poly Haven, see docs/CREDITS.md),
# rb/ (Microsoft Rocketbox: Assets/Avatars/Professions/Sports_Female_01), ict/x/ (ICT-FaceKit FaceXModel), mh/ and mhskin/ (MakeHuman base mesh and skins),
# baked/ and a python with numpy and Pillow. ASTCENC is the path to Arm's astcenc 5.
set -e; : ${SB_SCRATCH:?} ${ASTCENC:?}; PY=${PY:-python3}; cd "$(dirname "$0")"; mkdir -p $SB_SCRATCH/baked $SB_SCRATCH/shots
printf '#!/bin/zsh\nexec /Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup --python-exit-code 1 "$@"\n' > $SB_SCRATCH/bl.sh; chmod +x $SB_SCRATCH/bl.sh; B=$SB_SCRATCH/bl.sh
$B -P foliage.py
$PY dilate.py $SB_SCRATCH/baked/foliage_color_raw.png $SB_SCRATCH/baked/foliage_color.png
$PY dilate.py $SB_SCRATCH/baked/foliage_normal_raw.png $SB_SCRATCH/baked/foliage_normal.png linear
[[ -f $SB_SCRATCH/ict/skin_m.npz ]] || { $PY ict_load.py; $PY skinmap.py }
$B -P trees.py; $B -P props.py; $B -P landmarks.py; $B -P island.py; ./export_all.sh
$PY textures.py $SB_SCRATCH $ASTCENC ../../Assets/textures
