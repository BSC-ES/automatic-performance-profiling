#!/bin/bash
#####################################################################################################################
# remote_setup.sh
# Brief: This script clones and downloads the inidata if needed 
#####################################################################################################################

###################
# AS variables
###################
compilation=%COMMON_PATH_LOCATIONS.COMPILATION_ROOT%
binaries=%COMMON_PATH_LOCATIONS.BINARIES_ROOT%
inidata=%COMMON_PATH_LOCATIONS.INIDATA_ROOT%
project=%COMMON_PATH_LOCATIONS.PROJECT_ROOT%
model=%MODEL.NAME%
run_folder=%COMMON_PATH_LOCATIONS.RUN_ROOT%
root_dir=%CURRENT_ROOTDIR%
cfg=%COMMON_PATH_LOCATIONS.CFG%
platform=%DEFAULT.HPCARCH%
platform=${platform,,}
env_sources=${cfg}/env/${platform}/environment.env
model_origin="%MODEL.ORIGIN%"

function clone_nemo()
{
    mkdir -p ${dest_dir}
    cd ${dest_dir} || exit
    
    # Clone NEMO repository
    if [ ! -d nemo_${branch} ]; then
        git config --global http.sslVerify "false"
        git clone ${model_origin} nemo_${branch}
        git config --global http.sslVerify "true"
    fi
    
    cd nemo_${branch} || exit
    git checkout tags/${branch}

    if [ ! -d ${root_dir}/xios ]; then
        cd ${root_dir} || exit
        xios_origin="%MODEL.XIOS.ORIGIN%"
        xios_branch="%MODEL.XIOS.BRANCH%"
        git clone ${xios_origin} --branch ${xios_branch} xios
        cp ${project}/cfg/arch/${platform}/xios/* ${root_dir}/xios/arch
    fi

    if [ ! -d ${inidata}/original ]; then
        cd ${inidata} || exit
        mkdir -p original
        wget https://zenodo.org/record/3386310/files/ORCA2_ICE_v4.0.tar
        tar -xf ORCA2_ICE_v4.0.tar -C original
        gunzip original/*
        chmod -w original
        rm ORCA2_ICE_v4.0.tar
    fi
}

function clone_ecearth4()
{    
    # Create target directory
    mkdir -p ${dest_dir}
    cd ${dest_dir} || exit
    
    # Clone ECEARTH4 repository
    if [ ! -d ecearth4_${branch} ]; then
        git clone --recurse-submodules ${model_origin} ecearth4_${branch}
    fi
    
    cd ecearth4_${branch} || exit
    git checkout ${branch}
    git submodule update --init --recursive

    # Update config for AS to worl with SE
    sed -i "/- base.move:/a \ \ \ \ ignore_not_found: true" scripts/runtime/scriptlib/main.yml
    # Activate timing output log for NEMO
    sed -i 's/ln_timing   = .false./ln_timing   = .true./'  scripts/runtime/templates/nemo/nemo-oce.namelist.j2
    # Add trace launch script
    cp ${cfg}/trace/model/ecearth4/trace-run.sh.j2 scripts/runtime/templates/launch/

    cd ${dest_dir} || exit
    [ ! -d lucia-alternative ] && git clone https://earth.bsc.es/gitlab/es/lucia-alternative.git

    return 0
}

function clone_hpcw()
{
    mkdir -p ${dest_dir}
    cd ${dest_dir} || exit
    
    # Clone HPCW repository
    if [ ! -d hpcw_${branch} ]; then
        git clone ${model_origin} hpcw_${branch}
    fi


    cd hpcw_${branch} || exit
    git checkout ${branch}
}

#####################################################################################################################
# Brief: The toy model is built from the toy/ folder of this repository, so there is nothing to clone
#####################################################################################################################
function clone_toy()
{
    echo "[INFO] toy has no sources to clone, it is built from ${project}/toy"
}

################################################################################
# Brief: Create the venv that runs the post-processing, so the local platform needs no
#        system python with numpy, pandas, matplotlib, scipy and PyYAML
################################################################################
function setup_local_python()
{
    local venv=${project}/.venv-postprocessing

    [ -x ${venv}/bin/python ] && return 0
    python3 -m venv ${venv} || return 1
    ${venv}/bin/pip install -q ${project}/cfg/parser || return 1
}

function clone_tracing()
{
    if [ ! -d ${root_dir}/magiccut ]; then 
        git clone https://earth.bsc.es/gitlab/ces/magiccut.git --branch generic_platform $root_dir/magiccut
    fi
}

###################
# Start script
###################

source ${env_sources}
set +u
export PYTHONPATH=$PYTHONPATH:${project}
set -u

[ "${platform}" = "local" ] && { setup_local_python || exit 1; }

mkdir -p ${compilation}
mkdir -p ${inidata}
mkdir -p ${binaries}
mkdir -p ${run_folder}
mkdir -p ${inidata}

# Clone the model source code
branch=%MODEL.BRANCH%
dest_dir=${compilation}
if [ ! -d ${model}_${branch} ]; then
    clone_${model}
fi

tracing_enabled="%EXPERIMENT.APP_TESTS.TRACING.ENABLED%"
tracing_enabled=${tracing_enabled,,}

# If tracing is enabled, clone MagicCut
${tracing_enabled} && clone_tracing
