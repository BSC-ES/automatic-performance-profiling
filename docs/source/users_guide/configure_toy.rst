Configure TOY
=============

``TOY`` is a small MPI/C++ model that ships with the tool (``toy/`` in the repository) so a whole APP
experiment can be run and debugged without an HPC allocation, a model checkout or a release. It runs
a timestep loop over two components (``atmos`` and ``ocean``) that exchange a coupling value, costs
a fixed number of grid sweeps per timestep (``--work``, 200 by default), and writes a performance
report every run.

The experiment below runs on the machine you launch it from, through the reserved ``local``
Autosubmit platform: no scheduler, no remote filesystem, no account. In order to configure TOY and
the tests the workflow will run, you have to update the configuration file
``proj/auto-performance-profiling/autosubmit/configuration/user/model/toy/proj.yml`` located in your
experiment root.

Requirements
------------

An MPI C++ compiler and ``mpirun``:

.. code-block:: bash

  # Debian/Ubuntu
  sudo apt install libopenmpi-dev openmpi-bin
  # macOS
  brew install open-mpi

On a machine with environment modules, load its own OpenMPI name in
``cfg/arch/local/toy/toy_{prod,trace}.env``: every machine names the module differently, and the
files carry one ``case "$(hostname)"`` branch per host (``bsceshub0*`` is the one shipped).

Plus ``pdflatex`` for the PDF; without it the report stops after writing the ``.tex`` file. The
Python requirements of the analysis (``cfg/parser/pyproject.toml``) are installed by the setup job
into ``.venv-postprocessing`` in the project checkout, so the system python needs none of them.

Create the experiment
---------------------

TOY is the ``toy`` model of the APP repository itself, so the experiment is created from the
repository like for any other model, selecting the platform it runs on (``local`` here) and the
experiment description:

.. code-block:: bash

  autosubmit expid \
    -min \
    -H "local" \
    -d "toy on laptop" \
    --git_as_conf autosubmit/configuration/bootstrap.yml \
    -repo "https://github.com/BSC-ES/automatic-performance-profiling" \
    -b "master"

Autosubmit clones the repository into ``<AS_ROOT>/<expid>/proj/``. Once the experiment is created,
select the model and the project folder name in ``<AS_ROOT>/<expid>/conf/minimal.yml``:

.. code-block:: bash

  cd /esarchive/autosubmit/<expid>
  sed -i "/HPCARCH: .*/a \ \ MODEL: toy" conf/minimal.yml
  sed -i "s/^  PROJECT_DESTINATION: .*/  PROJECT_DESTINATION: auto-performance-profiling/" conf/minimal.yml

The default ``bootstrap.yml`` enables tracing, which needs Extrae and Paraver. On a machine without
them, comment the ``jobs-tracing.yml`` line of the same file inside the clone before creating the
workflow:

.. code-block:: bash

  vi proj/auto-performance-profiling/autosubmit/configuration/bootstrap.yml

Then create and run the workflow:

.. code-block:: bash

  autosubmit create <expid>
  autosubmit run <expid>
  autosubmit monitor <expid>

The experiment configuration and the job templates are read from the clone, which is also where the
model, the parser and the report run: the ``local`` platform has no scratch copy to synchronise.
To pick up a change in the repository, refresh the clone and recreate the workflow:

.. code-block:: bash

  rm -rf <AS_ROOT>/<expid>/proj/auto-performance-profiling
  autosubmit create <expid>

Configure the model
-------------------

The ``toy`` model ships the same tests as the other models, sized for a laptop. The main variables to
update in this config file are:

* COMPONENTS: Components of the model. The MPI ranks are split evenly over them, ``atmos`` first.
* REPORT_COMPONENTS: Components the report writes; the ranks are still split over COMPONENTS.
* ARCH_NAMES: Binaries to compile, ``toy_prod`` and ``toy_trace`` (the same model with the Extrae
  user-function markers compiled in). The arch files are located in ``cfg/arch/PLATFORM/toy/``.
* ORIGIN: empty, the sources ship with the tool.
* BRANCH: ``none``, there is nothing to clone.
* RESOLUTION: Resolution of the cases that are not weak scaling; a key of
  ``configurations/model/toy/resolutions.sh``.
* TEST_STEPS: number of steps to run in the different scalability jobs.
* OUTPUT: enables or disables the output (TRUE/FALSE).

.. code-block:: yaml

  # MODEL CONFIG
  MODEL:
    NAME: toy
    COMPONENTS: [atmos, ocean]
    REPORT_COMPONENTS: [atmos, ocean]

    # The toy is built from the toy/ folder of this repository, there is nothing to clone
    ORIGIN: ""
    BRANCH: none

    ARCH_NAMES: [toy_prod, toy_trace]

  EXPERIMENT:
    RESOLUTION: T42
    TEST_STEPS: 20
    OUTPUT: false

The grid points of every component and resolution are a table of the model, the ``RESOLUTION`` key
of a case selects its column:

.. code-block:: bash

  declare -A toy_resolutions
  toy_resolutions=(
      [atmos_T21]=20000   [ocean_T21]=5000
      [atmos_T42]=80000   [ocean_T42]=20000
      [atmos_T85]=320000  [ocean_T85]=80000
  )

The cost of a run is ``work × cells per process`` inner iterations per timestep; the ``--work``
option of the toy (200 by default) is what makes a case finish in a second or in a minute.

Configure the tests
-------------------

The tests configuration only has to be present if they are activated by commenting/uncommenting the
path to their jobs configuration file in the ``proj/auto-performance-profiling/autosubmit/configuration/bootstrap.yml``
file. Tracing also needs Extrae and Paraver, so comment its line on a machine without them.

Tracing
^^^^^^^

This test runs the ``toy_trace`` binary, which is compiled with the Extrae user-function markers. The
possible variables to configure for Tracing are:

* TIMESTEP_ZERO: TRUE/FALSE, true if the model runs a timestep 0, false otherwise. Used by MagicCut
  to cut the trace at the right timestep.
* TRACE_STEPS: Number of steps the model should run when tracing it.
* USER_FUNCTIONS_*: Variables used by the User Functions sampling script.

The following list variables have to be the same length:

* TEST_NAMES: List of test names to run.
* NAMES: List of unique names for each test.
* PROCESSORS: List of processors used by each test.
* THREADS: List of threads used by each test.
* TEST_CONFIG: Resolution on which the test will run.
* ARCH_NAME: Arch to be used to run the tracing model; it has to be defined in the MODEL.ARCH_NAMES
  list.

.. code-block:: yaml

  # TRACE CONFIG
  TRACING:
    TIMESTEP_ZERO: false
    TRACE_STEPS: 6

    # CONFIG FOR USER FUNCTIONS
    USER_FUNCTIONS_PROC: 2
    USER_FUNCTIONS_THREADS: 1

    TEST_NAMES: [T42]
    NAMES:      [toy_trace_4]
    PROCESSORS: [4]
    THREADS:    [1]
    TEST_CONFIG: T42
    ARCH_NAME: toy_trace

Strong Scaling
^^^^^^^^^^^^^^

The possible variables to configure for Strong Scaling are:

* TEST_NAMES: List of test names to run.
* NAMES: List of unique names for each test.
* PROCESSORS: List of processors used by each test.
* THREADS: List of threads used by each test.
* TEST_CONFIG: Resolution on which the test will run.
* ARCH_NAME: Arch to be used to run the model; it has to be defined in the MODEL.ARCH_NAMES list.

.. code-block:: yaml

  # STRONG SCALING CONFIG
  STRONGSCALING:
    TEST_NAMES: [T42, T42, T42]
    NAMES:      [toy_2, toy_4, toy_8]
    PROCESSORS: [2, 4, 8]
    THREADS:    [1, 1, 1]
    TEST_CONFIG: T42
    ARCH_NAME: toy_prod

Weak Scaling
^^^^^^^^^^^^

The Weak Scaling configuration differs from the rest, since the test names indicate the resolution
and each case keeps the same number of grid points per rank while the grid grows. The processors of
every case are computed from the base case: ``BASE_PROCS`` scaled by the grid points of the case over
the grid points of ``BASE_RESOLUTION``, both taken from the resolution table above. This test is
disabled by default, like in every model.

The following list variables have to be the same length:

* TEST_NAMES: List of resolutions to run for each test.
* NAMES: List of unique names for each test.
* PROCESSORS: List of processors requested by Autosubmit per task; the value is overridden by the
  computed one at run time, so one entry per test is enough.
* THREADS: List of threads used by each test.
* RESOLUTION: List of resolutions run by each test, keys of the resolution table above.
* TEST_CONFIG: Resolution of the base case.
* ARCH_NAME: Arch to be used to run the weak scaling model; it has to be defined in the
  MODEL.ARCH_NAMES list.

.. code-block:: yaml

  # WEAKSCALING CONFIG
  WEAKSCALING:
    BASE_PROCS: 2
    BASE_RESOLUTION: T21
    NAMES:      [T21, T42, T85]
    TEST_NAMES: [T21, T42, T85]
    PROCESSORS: [1, 1, 1]
    THREADS:    [1, 1, 1]
    RESOLUTION: [T21, T42, T85]
    TEST_CONFIG: T21
    ARCH_NAME: toy_prod

Compilation Efficiency
^^^^^^^^^^^^^^^^^^^^^^

The configuration of the Compilation Efficiency test follows the same idea as the Weak Scaling; the
arch names define which binary each test should be run with, and the test names group the runs that
are compared in the same scalability table:

The following list variables have to be the same length:

* TEST_NAMES: List of the test case names; each value groups its runs in one scalability table, so
  runs sharing a value are compared against each other.
* ARCH_NAMES: List of the arch configs to run for each test; they have to be defined in
  MODEL.ARCH_NAMES.
* NAMES: List of unique names for each test.
* PROCESSORS: List of processors used by each test.
* THREADS: List of threads used by each test.
* TEST_CONFIG: Resolution on which the test will run.

.. code-block:: yaml

  # COMPILATION EFFICIENCY CONFIG
  COMPILATION_EFFICIENCY:
    TEST_NAMES: [toy_prod, toy_trace]
    ARCH_NAMES: [toy_prod, toy_trace]
    NAMES:      [prod_4, trace_4]
    PROCESSORS: [4, 4]
    THREADS:    [1, 1]
    TEST_CONFIG: T42

Reading the results
-------------------

Every case leaves ``toy-timing.output`` in its run directory, which is what the parser reads
(``toy-timing`` format, ``cfg/parser/src/models/toy.py``):

.. code-block:: text

  # TOY performance report
  # steps: 5   dt: 1800.0 s   work: 200   simulated years: 0.00028539
  # layout: atmos=0-1 ocean=2-3
  #
  # summary (seconds; sypd = simulated years per wall day)
  component,ranks,first_rank,last_rank,cells,cells_per_rank,mean_step_s,min_step_s,max_step_s,wall_s,sypd
  atmos,2,0,1,80000,40000,0.037897,0.037529,0.038110,0.189487,130.12761870
  ocean,2,2,3,20000,10000,0.009400,0.009353,0.009534,0.046998,524.65561450
  coupler,4,,,,,0.028558,0.028176,0.028739,0.142790,
  total,4,0,3,,,0.037937,0.037541,0.038194,0.189717,129.97034201
  Model speed excl overhead: 129.992632

The summary is CSV after the ``#`` comments, so ``pandas.read_csv(path, comment="#", nrows=4)``
reads its four rows (the ``#``-free lines that follow are the per-timestep series), and the same
run can be checked without the workflow by running the toy by hand:

.. code-block:: bash

  cd toy
  make
  ./run.sh -p 4 --steps 20 --grid atmos:80000,ocean:20000

The ``coupler`` row is the coupling exchange as seen by the slowest rank: it includes waiting for
the components that finish earlier, which is what a real coupler costs, so a large ``coupler`` time
means the components are imbalanced, not that the exchange is slow.

A meaningful curve needs the cases to run one at a time
--------------------------------------------------------

A local platform runs every ready job at once, and the toy cases are ready together. Measuring a
scaling curve that way mixes the model with the oversubscription of the machine: the cases contend
for the same cores and the fastest case looks like the slowest. ``LOCAL.yml`` sets
``CONFIG.MAXWAITINGJOBS: 1`` so Autosubmit submits one job at a time, and the curve shows the model.
