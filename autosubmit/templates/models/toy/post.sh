#!/bin/bash
project=%COMMON_PATH_LOCATIONS.PROJECT_ROOT%

# Component rank counts for the current run.
declare -Ag toy_ranks

# Brief: Divide ranks evenly, assigning any remainder to earlier components.
# The binary splits the ranks over MODEL.COMPONENTS too, so the split has to follow it, not the
# reported subset. Global: components, toy_ranks. Parameter: total ranks.
function toy_component_split()
{
    local total=$1
    local count=${#components[@]}
    local base=$((total / count))
    local remainder=$((total % count))
    local name

    for name in "${components[@]}"; do
        toy_ranks[${name}]=${base}
        if [ ${remainder} -gt 0 ]; then
            toy_ranks[${name}]=$((base + 1))
            remainder=$((remainder - 1))
        fi
    done
}

# Brief: Write component ranges for cut_trace.
# Paraver task IDs are 1-based, so these ranges are shifted from MPI ranks.
# The trace has a block per component, so the geometry covers every component of the model.
# Parameter: output file. Global: components, toy_ranks.
function toy_save_job_geometry()
{
    local out=$1
    local first=0 name last geometry

    # Avoid printf: Autosubmit treats %% as a placeholder while rendering this template.
    {
        echo "unset job_geometry"
        echo "declare -Ag job_geometry"
        geometry="job_geometry=("
        for name in "${components[@]}"; do
            first=$((first + 1))
            last=$((first + toy_ranks[${name}] - 1))
            geometry+=" [\"${name}\"]=\"${first}-${last}\""
            first=${last}
        done
        echo "${geometry})"
    } > ${out}
}

# Brief: Read one row's SYPD; the total row is the case-level metric.
# Parameters: report file, row name. Returns '-' if either is missing.
function toy_report_sypd()
{
    local report=$1
    local row=$2
    local value=""

    if [ -f "${report}" ]; then
        value=$(awk -F, -v row="${row}" '$1 == row && NF >= 11 { print $NF }' "${report}")
    fi

    echo "${value:--}"
}

# Brief: Write case metadata and cut component traces for tracing runs.
# Global: project, run_dir, current_member, report_components, test_procs, test_threads, i.
function post_toy()
{
    local resolution=%EXPERIMENT.RESOLUTION%
    local component cells total_cells=0
    local toy_report=${run_dir}/toy-timing.output
    local -a ws_resolutions

    cd ${run_dir} || exit

    # shellcheck source=proj/auto-performance-profiling/configurations/model/toy/resolutions.sh
    . ${project}/configurations/model/toy/resolutions.sh

    if [ "${current_member}" = "weakscaling" ]; then
        ws_resolutions=($(bashify_array "%WEAKSCALING.RESOLUTION%"))
        resolution=${ws_resolutions[$i]}
    fi

    model_tasks=${test_procs[$i]}
    if [ "${current_member}" = "weakscaling" ]; then
        local base_nproc="%WEAKSCALING.BASE_PROCS%"
        local base_resolution="%WEAKSCALING.BASE_RESOLUTION%"
        local base_cells=0 resolution_cells=0
        for component in "${components[@]}"; do
            resolution_cells=$((resolution_cells + ${toy_resolutions[${component}_${resolution}]:-0}))
            base_cells=$((base_cells + ${toy_resolutions[${component}_${base_resolution}]:-0}))
        done
        model_tasks=$((base_nproc * resolution_cells / base_cells))
    fi
    model_threads=${test_threads[$i]:-1}
    model_resolution=${resolution}
    model_sypd=$(toy_report_sypd ${toy_report} total)

    toy_component_split ${model_tasks}

    for component in "${report_components[@]}"; do
        cells=${toy_resolutions[${component}_${resolution}]:-0}
        total_cells=$((total_cells + cells))
        declare "${component}_tasks=${toy_ranks[${component}]}"
        declare "${component}_threads=${model_threads}"
        declare "${component}_resolution=${resolution}"
        declare "${component}_grid_points=${cells}"
        declare "${component}_sypd=$(toy_report_sypd ${toy_report} ${component})"
    done
    model_grid_points=${total_cells}

    variables_to_report="tasks resolution threads grid_points sypd"

    # Ensure a stale YAML file does not take precedence over this CSV.
    rm -f ${run_dir}/${test}-test_info.yaml

    report_test_cfg ${variables_to_report} > ${run_dir}/${test}-test_info.csv

    if [ "${current_member}" = "tracing" ]; then
        if [ ! -f "%MODEL.NAME%.prv" ]; then
            echo "[ERROR] %MODEL.NAME%.prv not found in ${run_dir}; the run was not traced" >&2
            return 1
        fi
        toy_save_job_geometry ${run_dir}/job_geometry.sh
        cut_trace ${run_dir}/job_geometry.sh ${run_dir}/%MODEL.NAME%.prv
    fi
}
