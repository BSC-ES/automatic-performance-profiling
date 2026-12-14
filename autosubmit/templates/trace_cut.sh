#!/bin/bash
#####################################################################################################################
# trace_cut.sh
# Brief: This script cuts the component traces by the component fastest timestep
#####################################################################################################################

###################
# AS variables
###################
run_root=%COMMON_PATH_LOCATIONS.RUN_ROOT%
magiccut=%CURRENT_ROOTDIR%/magiccut/magicCut
timestep_zero=%TRACING.TIMESTEP_ZERO%
trace_steps=%TRACING.TRACE_STEPS%
cfg=%COMMON_PATH_LOCATIONS.CFG%
model=%MODEL.NAME%
platform=%DEFAULT.HPCARCH%
platform=${platform,,}
env_sources=${cfg}/env/${platform}/environment.env
member="tracing"

# shellcheck source=proj/auto-performance-profiling/cfg/utils/bash/utils.sh
. ${cfg}/utils/bash/utils.sh

names=($(bashify_array "%TRACING.NAMES%"))
tests=($(bashify_array "%TRACING.TEST_NAMES%" true))
components=($(bashify_array "%MODEL.REPORT_COMPONENTS%" true))

source ${env_sources}

if [ ! -x "${magiccut}" ]; then
    echo "[ERROR] magicCut not found at ${magiccut}." >&2
    echo "        It is cloned by REMOTE_SETUP; check that the git server is reachable from this host." >&2
    exit 1
fi

for test in "${tests[@]}"
do
    test_name=$member/$test
    case ${model} in
        "monarch")
            dt_int=%MONARCH.DT_INT%
            nhours=%TRACING.NHOURS%
            magiccut_steps=$((nhours*3600/dt_int))
        ;;
        *)
            magiccut_steps=${trace_steps}
        ;;
    esac
    
    for name in "${names[@]}"
    do
        trace_folder=${run_root}/${test_name}/run_${name}
        cd ${trace_folder} || exit

        test_info_fn=${name}-ts_test_info.csv
        echo "component,fastest_ts_time" > ${test_info_fn}

        for component in "${components[@]}"; do
            curr_mc_steps=${magiccut_steps}
            if [ "${timestep_zero^^}" != "TRUE" ] && [ "${component}" = "oifs" ]; then
                curr_mc_steps=$((magiccut_steps+1))
            fi
            ${magiccut} $component.prv $curr_mc_steps | tee ${component}_magiccut.log
            grep "Worst / best" ${component}_magiccut.log | awk -F ' ' '{print $8}' > ${component}_fastest_ts.txt
            
            echo "${component},$(echo $(cat ${component}_fastest_ts.txt) / 1000000000 | bc -l)" >> ${test_info_fn}
        done
    done
done
