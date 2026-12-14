#!/bin/bash

#####################################################################################################################
# inidata.sh
# Brief: Creates the inidata folders of the enabled tests.
#        Shared by ini.sh, which runs once during the setup, and tests.sh (PREPARE_TESTS), which runs on every
#        workflow run, so a test enabled after the setup still gets its inidata folder.
#####################################################################################################################

#####################################################################################################################
# Brief: Fills the inidata folder of one NEMO test from the original data
# Parameters:
#   - $1: test inidata folder, e.g. <inidata>/tracing/BENCH
#   - $2: test name
#   - $3: test_config of the test type
# Global:
#   - inidata, project, model
#####################################################################################################################
function inidata_nemo()
{
    local folder=$1
    local test_config=$3

    if [ "${test_config}" = "BENCH" ]; then
        cp ${project}/cfg/utils/${model}/iodef.xml ${folder}
        cp ${project}/cfg/utils/${model}/context_${model}.xml ${folder}
    else
        ln -rsf ${inidata}/original/* ${folder}
        rsync -rv --exclude=.nc ${inidata}/original/ ${folder}
    fi
}

function inidata_ecearth4() { return 0; }
function inidata_hpcw() { return 0; }

#####################################################################################################################
# Brief: Ensures the inidata folder of every test of one test type exists and is filled
#        The copy is idempotent, so re-running it keeps a folder that was created by an earlier run usable.
# Parameters:
#   - $1: test type folder, e.g. tracing
#   - $2: space separated list of test names
#   - $3: test_config of the test type
# Global:
#   - inidata, project, model
#####################################################################################################################
function create_inidata()
{
    local test_type=$1
    local tests=$2
    local test_config=$3
    local test folder

    for test in ${tests}; do
        folder=${inidata}/${test_type}/${test}
        mkdir -p "${folder}"
        if ! declare -F "inidata_${model}" >/dev/null; then
            echo "[INFO] ${model} does not stage inidata, ${test_type}/${test} left empty"
            continue
        fi
        inidata_${model} "${folder}" "${test}" "${test_config}"
    done
}
