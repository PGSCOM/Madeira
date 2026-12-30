#!/bin/sh
# Madeira 0.3.1-eac (24 Dec 2026): prepares the sources of the Wine Linux engine for an iOS build.
# Upstreams are those of Voile v26.3.0-28 and have not moved since 19 Dec (checked 24 Dec 2026:
# voile-lkd main = ab14bb1, neptune = 852de35, dxmt = d4002d6), so the patches are those of
# ../2026-12-19, unchanged; this script applies them and checks every base revision first.
#   apply-ab14bb1.sh VOILE_LKD [NEPTUNE] [DXMT]
# VOILE_LKD: a voile-lkd checkout at ab14bb1 with its fex submodule initialised (ea5cd56).
set -eu

here=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
patches="$here/../2026-12-19"
voile=$(CDPATH= cd -- "${1:?voile-lkd checkout (with its fex submodule) expected}" && pwd)
fex="$voile/fex"

check_revision() {
    actual=$(git -C "$1" rev-parse --verify HEAD)
    if [ "$actual" != "$2" ]; then
        printf 'Unexpected revision in %s (expected %s, found %s).\n' "$1" "$2" "$actual" >&2
        exit 1
    fi
}

check_revision "$voile" ab14bb1747f6f3bfa0bf326430c42c9e58e7a0b9
check_revision "$fex" ea5cd565957966dd12e8404cd955861b459e332f
git -C "$voile" apply --check --index "$patches/fexdarwin-ios-ab14bb1.patch" "$patches/lkd-ios-ab14bb1.patch"
git -C "$fex" apply --check --index "$patches/fex-ios-ea5cd56.patch"

if [ -n "${2:-}" ]; then
    neptune=$(CDPATH= cd -- "$2" && pwd)
    check_revision "$neptune" 852de356ba34320c82798f6a2d1a1719bf8286ef
    git -C "$neptune" apply --check --index "$patches/neptune-embedded-852de35.patch"
fi
if [ -n "${3:-}" ]; then
    dxmt=$(CDPATH= cd -- "$3" && pwd)
    check_revision "$dxmt" d4002d6f9ca7e0b0f88c8b8eb7ab9de62a0a2f81
    git -C "$dxmt" apply --check --index "$patches/dxmt-ios-native-d4002d6.patch"
fi

git -C "$voile" apply --index "$patches/fexdarwin-ios-ab14bb1.patch" "$patches/lkd-ios-ab14bb1.patch"
git -C "$fex" apply --index "$patches/fex-ios-ea5cd56.patch"
[ -z "${2:-}" ] || git -C "$neptune" apply --index "$patches/neptune-embedded-852de35.patch"
[ -z "${3:-}" ] || git -C "$dxmt" apply --index "$patches/dxmt-ios-native-d4002d6.patch"
echo "Engine sources ready (voile-lkd ab14bb1, FEX ea5cd56${2:+, Neptune 852de35}${3:+, DXMT d4002d6})."
