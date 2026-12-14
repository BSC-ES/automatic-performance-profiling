#!/bin/bash
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
procs=4

while [[ $# -gt 0 ]]; do
    case "$1" in
        -p|--procs) procs=$2; shift 2 ;;
        *) break ;;
    esac
done

[[ -x ${here}/toy ]] || make -C "${here}" >/dev/null

# Laptops have fewer cores than the ranks we like to launch; OpenMPI calls that oversubscribe.
options=()
if mpirun --version 2>/dev/null | grep -qi openmpi; then
    options+=(--oversubscribe)
fi

exec mpirun "${options[@]}" -np "${procs}" "${here}/toy" "$@"
