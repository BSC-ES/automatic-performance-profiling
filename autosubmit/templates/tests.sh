#!/bin/bash
#####################################################################################################################
# tests.sh
# Brief: This creates the members necessary folders
#####################################################################################################################

###################
# AS variables
###################
cfg=%COMMON_PATH_LOCATIONS.CFG%
platform=%DEFAULT.HPCARCH%
platform=${platform,,}
env_sources=${cfg}/env/${platform}/environment.env
inidata=%COMMON_PATH_LOCATIONS.INIDATA_ROOT%
project=%COMMON_PATH_LOCATIONS.PROJECT_ROOT%
run_root=%COMMON_PATH_LOCATIONS.RUN_ROOT%
model=%MODEL.NAME%

# shellcheck source=proj/auto-performance-profiling/cfg/utils/bash/inidata.sh
. ${cfg}/utils/bash/inidata.sh

###################
# Start script
###################

source ${env_sources}

if [ "%EXPERIMENT.APP_TESTS.WEAKSCALING.ENABLED%" == "TRUE" ]; then
    mkdir -p $run_root/weakscaling
fi
if [ "%EXPERIMENT.APP_TESTS.STRONGSCALING.ENABLED%" == "TRUE" ]; then
    mkdir -p $run_root/strongscaling
fi
if [ "%EXPERIMENT.APP_TESTS.COMPILATION_EFFICIENCY.ENABLED%" == "TRUE" ]; then
    mkdir -p $run_root/compilation_efficiency
fi
if [ "%EXPERIMENT.APP_TESTS.TRACING.ENABLED%" == "TRUE" ]; then
    mkdir -p $run_root/tracing
fi
if [ "%EXPERIMENT.APP_TESTS.HARDWARE_BENCHMARKS.ENABLED%" == "TRUE" ]; then
    mkdir -p $run_root/hardware_benchmarks
fi

# The setup job creates the inidata once; repeat it here so a test enabled after that run still finds its folder
declare -A enabled_members=(
    ["tracing"]="%EXPERIMENT.APP_TESTS.TRACING.ENABLED%"
    ["strongscaling"]="%EXPERIMENT.APP_TESTS.STRONGSCALING.ENABLED%"
    ["weakscaling"]="%EXPERIMENT.APP_TESTS.WEAKSCALING.ENABLED%"
    ["compilation_efficiency"]="%EXPERIMENT.APP_TESTS.COMPILATION_EFFICIENCY.ENABLED%"
)

mkdir -p ${inidata}
cd ${inidata} || exit

for member in "${!enabled_members[@]}"; do
    ! ${enabled_members[$member],,} && continue
    case "$member" in
        "compilation_efficiency")
            folder="compilation_efficiency"
            tests="%COMPILATION_EFFICIENCY.TEST_NAMES%"
            test_config="%COMPILATION_EFFICIENCY.TEST_CONFIG%"
            ;;
        "weakscaling")
            folder="weakscaling"
            tests="%WEAKSCALING.TEST_NAMES%"
            test_config="%WEAKSCALING.TEST_CONFIG%"
            ;;
        "strongscaling")
            folder="strongscaling"
            tests="%STRONGSCALING.TEST_NAMES%"
            test_config="%STRONGSCALING.TEST_CONFIG%"
            ;;
        "tracing")
            folder="tracing"
            tests="%TRACING.TEST_NAMES%"
            test_config="%TRACING.TEST_CONFIG%"
            ;;
        *)
            continue
            ;;
    esac

    tests=${tests//[\[,\]]/}
    tests=$(for v in $tests; do echo "$v"; done | sort | uniq | xargs)

    create_inidata "${folder}" "${tests}" "${test_config}"
done