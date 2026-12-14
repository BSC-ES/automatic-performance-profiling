#!/bin/bash
#####################################################################################################################
# ini.sh
# Brief: This script creates the necessary inidata folders 
#####################################################################################################################

set -xuve
###################
# AS variables
###################
cfg=%COMMON_PATH_LOCATIONS.CFG%
platform=%DEFAULT.HPCARCH%
platform=${platform,,}
env_sources=${cfg}/env/${platform}/environment.env
inidata=%COMMON_PATH_LOCATIONS.INIDATA_ROOT%
project=%COMMON_PATH_LOCATIONS.PROJECT_ROOT%
model=%MODEL.NAME%

# shellcheck source=proj/auto-performance-profiling/cfg/utils/bash/inidata.sh
. ${cfg}/utils/bash/inidata.sh

###################
# Start script
###################

source ${env_sources}

mkdir -p ${inidata}
cd ${inidata}

declare -A enabled_members=(
    ["tracing"]="%EXPERIMENT.APP_TESTS.TRACING.ENABLED%"
    ["strongscaling"]="%EXPERIMENT.APP_TESTS.STRONGSCALING.ENABLED%"
    ["weakscaling"]="%EXPERIMENT.APP_TESTS.WEAKSCALING.ENABLED%"
    ["compilation_efficiency"]="%EXPERIMENT.APP_TESTS.COMPILATION_EFFICIENCY.ENABLED%"
)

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




