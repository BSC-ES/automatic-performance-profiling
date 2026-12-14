#!/bin/bash
# The compile job stores binaries outside scalability.sh's globals.
binaries=%COMMON_PATH_LOCATIONS.BINARIES_ROOT%
# Ranks are split over every component of the model; REPORT_COMPONENTS only picks the reported rows.
components=($(bashify_array "%MODEL.COMPONENTS%" true))

# Brief: Build --grid from a resolution key.
# Global: project, components.
# Parameter: resolution name. Returns the option on stdout.
function toy_grid()
{
    local resolution=$1
    local component cells grid=""

    # shellcheck source=proj/auto-performance-profiling/configurations/model/toy/resolutions.sh
    . ${project}/configurations/model/toy/resolutions.sh

    for component in "${components[@]}"; do
        cells=${toy_resolutions[${component}_${resolution}]:-}
        if [ -z "${cells}" ]; then
            echo "[ERROR] resolution '${resolution}' has no '${component}_${resolution}' entry in" >&2
            echo "        ${project}/configurations/model/toy/resolutions.sh" >&2
            return 1
        fi
        grid+="${component}:${cells},"
    done

    echo "--grid ${grid%,}"
}

# Brief: Build the platform's MPI launcher command.
# Global: platform. Parameter: process count.
function toy_launcher()
{
    local nproc=$1
    local oversubscribe=""

    case "${platform}" in
        "mn5"|"marenostrum5")
            echo "srun -n ${nproc}"
        ;;
        *)
            # Laptops have fewer cores than the test asks for; OpenMPI calls that oversubscribe
            mpirun --version 2>/dev/null | grep -qi openmpi && oversubscribe="--oversubscribe"
            echo "mpirun ${oversubscribe} -n ${nproc}"
        ;;
    esac
}

# Brief: Run the case and write its timing report.
# Global: binaries, cfg, model, platform, run_root, project, test_name, arch_name, current_member.
function run_toy()
{
    local env_file=${cfg}/arch/${platform}/${model}/${arch_name}.env
    local resolution="%EXPERIMENT.RESOLUTION%"
    local test_steps="%EXPERIMENT.TEST_STEPS%"
    local run_id="%CURRENT_NAME%"
    local nproc="%NUMPROC%"
    local run_dir=${run_root}/${test_name}/run_${run_id}
    local toy_bin=${binaries}/${arch_name}/toy
    local grid launcher component_list

    [ -f "${env_file}" ] && . ${env_file}

    [ ${current_member} = "weakscaling" ] && resolution="%CURRENT_RESOLUTION%"
    [ ${current_member} = "tracing" ] && test_steps="%TRACING.TRACE_STEPS%"

    if [ ! -x "${toy_bin}" ]; then
        echo "[ERROR] ${toy_bin} not found, check the REMOTE_COMPILATION job of arch ${arch_name}" >&2
        exit 1
    fi

    mkdir -p ${run_dir}
    cd ${run_dir} || exit

    grid=$(toy_grid "${resolution}") || exit 1
    launcher=$(toy_launcher "${nproc}")
    component_list=$(IFS=,; echo "${components[*]}")

    if [ "${current_member}" = "tracing" ]; then
        local trace_prefix="%MODEL.NAME%"
        rm -f "${trace_prefix}.prv" "${trace_prefix}.pcf" "${trace_prefix}.row"
        cp ${cfg}/trace/model/${model}/extrae_functions.txt ${run_dir}/
        generate_extrae_user_functions ${toy_bin} ${run_dir}/extrae_functions.txt > ${run_dir}/extrae_functions_for_xml.txt
        configure_extrae ${run_dir}
        create_trace_sh ${run_dir}
        time ${launcher} ./trace.sh ${toy_bin} ${grid} --components ${component_list} --steps ${test_steps} --report toy-timing.output || true
        if [ ! -s "${trace_prefix}.prv" ]; then
            echo "[ERROR] ${trace_prefix}.prv was not produced by the tracing run" >&2
            exit 1
        fi
    else
        time ${launcher} ${toy_bin} ${grid} --components ${component_list} --steps ${test_steps} --report toy-timing.output
    fi
}
