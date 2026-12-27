#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
# Keep DEBUG enabled for the automated player and optimize the simulations.
exec swift test -Xswiftc -O "$@"
