#!/bin/bash
# Grid points of every toy component per resolution: the resolution knob of the model.

declare -A toy_resolutions
toy_resolutions=(
    [atmos_T21]=20000   [ocean_T21]=5000
    [atmos_T42]=80000   [ocean_T42]=20000
    [atmos_T85]=320000  [ocean_T85]=80000
)
