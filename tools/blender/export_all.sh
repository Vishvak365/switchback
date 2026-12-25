#!/bin/zsh
# Both bodies with helmets and hair, then every bike. Needs SB_SCRATCH (see build.sh).
set -e; cd "$(dirname "$0")"; B=$SB_SCRATCH/bl.sh
for b in m f; do BODY=$b $B -P rider_export.py; done
BODY=m $B -P rider_export.py -- bikes
