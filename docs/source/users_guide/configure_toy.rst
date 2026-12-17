Configure the TOY model
=======================

The toy model is a small MPI/C++ model that ships with the tool (``toy/`` in the repository) so a
whole APP experiment can be run and debugged without an HPC allocation, a model checkout or a
release. It is meant to mimic the behavior of a real climate model: it runs a timestep loop over two
components (``atmos`` and ``ocean``) that exchange a coupling value, costs a fixed number of grid
sweeps per timestep (``--work``, 200 by default), and writes a performance report on every run.

The experiment below runs on the machine you launch it from, through the reserved ``local``
Autosubmit platform. In order to configure TOY and
the tests the workflow will run, you have to update the configuration file
``proj/auto-performance-profiling/autosubmit/configuration/user/model/toy/proj.yml`` located in your
experiment root.

Requirements
------------

* **Autosubmit**, which manages the workflow and is required to run it. See the
  `installation guide <https://autosubmit.readthedocs.io/en/master/installation/index.html>`_.
* **An MPI C++ compiler and the ``mpirun`` launcher**, to compile and run the model. On
  Debian/Ubuntu and macOS, OpenMPI can be installed with:

  .. code-block:: bash

    # Debian/Ubuntu
    sudo apt install libopenmpi-dev openmpi-bin
    # macOS
    brew install open-mpi

  On a machine with environment modules, add the machine's OpenMPI module name to
  ``cfg/arch/local/toy/toy_{prod,trace}.env``: every machine names the module differently, and the
  files carry one ``case "$(hostname)"`` branch per host (``bsceshub0*`` is the one shipped).
* **``pdflatex``**, to generate the final PDF report. Without it the report stops after writing the ``.tex`` file.
* **Python 3.9+**, to install the Python requirements of the analysis (``cfg/parser/pyproject.toml``). These are installed automatically by the setup job
  into ``.venv-postprocessing`` in the project checkout.

Create the TOY experiment
-------------------------

TOY is the ``toy`` model of the APP repository itself, so the experiment is created from the
repository like any other model, selecting the platform it runs on (``local`` here) and the
experiment description:

.. code-block:: bash

  autosubmit expid \
    -min \
    -H "local" \
    -d "toy on laptop" \
    --git_as_conf autosubmit/configuration/bootstrap.yml \
    -repo "https://github.com/BSC-ES/automatic-performance-profiling" \
    -b "master"

This command reports the experiment ID (``<expid>``) that will be created in ``<AS_ROOT>/<expid>``,
``<AS_ROOT>`` being the Autosubmit experiments root folder defined by your Autosubmit installation.
Once the experiment is created, select the model and the project folder name in
``<AS_ROOT>/<expid>/conf/minimal.yml``:

.. code-block:: bash

  cd /esarchive/autosubmit/<expid>
  sed -i "/HPCARCH: .*/a \ \ MODEL: toy" conf/minimal.yml
  sed -i "s/^  PROJECT_DESTINATION: .*/  PROJECT_DESTINATION: auto-performance-profiling/" conf/minimal.yml

Run the ``autosubmit refresh`` command to clone the repository into ``<AS_ROOT>/<expid>/proj/``
and update the experiment configuration:

.. code-block:: bash

  autosubmit refresh <expid>

Configure the model
-------------------

The ``toy`` model is configured through the ``proj/auto-performance-profiling/autosubmit/configuration/user/model/toy/proj.yml`` file. The main variables to
update in this config file are:

* COMPONENTS: Components of the model. The MPI ranks are split evenly over them, ``atmos`` first.
* REPORT_COMPONENTS: Components included in the report. The ranks are still split over COMPONENTS.
* ARCH_NAMES: Binaries to compile: ``toy_prod``, ``toy_trace`` (the same model with the Extrae
  user-function markers compiled in) and ``toy_slow`` (the same model built without optimisation,
  to compare builds). The arch files are located in ``cfg/arch/PLATFORM/toy/``.
* ORIGIN: empty, the sources ship with the tool.
* BRANCH: ``none``, there is nothing to clone.
* RESOLUTION: Resolution of the cases that are not weak scaling. A key of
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

    ARCH_NAMES: [toy_prod, toy_trace, toy_slow]

  EXPERIMENT:
    RESOLUTION: T42
    TEST_STEPS: 20
    OUTPUT: false

The grid points of every component and resolution are defined in the resolution table of the model,
``configurations/model/toy/resolutions.sh``. The ``RESOLUTION`` key of a case selects its entry:

.. code-block:: bash

  declare -A toy_resolutions
  toy_resolutions=(
      [atmos_T21]=20000   [ocean_T21]=5000
      [atmos_T42]=80000   [ocean_T42]=20000
      [atmos_T85]=320000  [ocean_T85]=80000
  )

The cost of a run is ``work × cells per process`` inner iterations per timestep, the ``--work``
option of the toy (200 by default) is what makes a case finish in seconds or minutes.

Configure the tests
-------------------

A test is enabled by uncommenting the path to its jobs configuration file in
``proj/auto-performance-profiling/autosubmit/configuration/bootstrap.yml``, and its settings then
have to be present in ``proj/auto-performance-profiling/autosubmit/configuration/user/model/toy/proj.yml``.
Tracing also needs Extrae and Paraver, so comment out its line on a machine without them.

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
* ARCH_NAME: Arch to be used to run the tracing model. It has to be defined in the MODEL.ARCH_NAMES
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
* SPLITS: Number of repetitions of the same test to run (defaults to 1). The analysis averages the
  repetitions and reports their standard deviation.
* TEST_CONFIG: Resolution on which the test will run.
* ARCH_NAME: Arch to be used to run the model. It has to be defined in the MODEL.ARCH_NAMES list.

.. code-block:: yaml

  # STRONG SCALING CONFIG
  STRONGSCALING:
    TEST_NAMES: [T42, T42, T42]
    NAMES:      [toy_2, toy_4, toy_8]
    PROCESSORS: [2, 4, 8]
    THREADS:    [1, 1, 1]
    SPLITS: 3
    TEST_CONFIG: T42
    ARCH_NAME: toy_prod

Weak Scaling
^^^^^^^^^^^^

The Weak Scaling configuration differs from the rest, since the test names indicate the resolution
and each case keeps the same number of grid points per rank while the grid grows. The processors of
every case are computed from the base case: ``BASE_PROCS`` scaled by the grid points of the case over
the grid points of ``BASE_RESOLUTION``, both taken from the resolution table above. This test is
disabled by default, as in every model.

The following list variables have to be the same length:

* TEST_NAMES: List of resolutions to run for each test.
* NAMES: List of unique names for each test.
* PROCESSORS: List of processors requested by Autosubmit per task. The value is overridden by the
  computed one at run time, so one entry per test is enough.
* THREADS: List of threads used by each test.
* SPLITS: Number of repetitions of the same test to run (defaults to 1). The analysis averages the
  repetitions and reports their standard deviation.
* RESOLUTION: List of resolutions run by each test, keys of the resolution table above.
* TEST_CONFIG: Resolution of the base case.
* ARCH_NAME: Arch to be used to run the weak scaling model. It has to be defined in the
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
    SPLITS: 3
    TEST_CONFIG: T21
    ARCH_NAME: toy_prod

Compilation Efficiency
^^^^^^^^^^^^^^^^^^^^^^

The Compilation Efficiency test compares builds of the model. The arch names define which binary
each case runs with, and the test names group the cases compared in the same scalability table.

The following list variables have to be the same length:

* TEST_NAMES: List of the test case names. Each value groups its runs in one scalability table, so
  runs sharing a value are compared against each other.
* ARCH_NAMES: List of the arch configs to run for each test. They have to be defined in
  MODEL.ARCH_NAMES.
* NAMES: List of unique names for each test.
* PROCESSORS: List of processors used by each test.
* THREADS: List of threads used by each test.
* SPLITS: Number of repetitions of the same test to run (defaults to 1). The analysis averages the
  repetitions and reports their standard deviation.
* TEST_CONFIG: Resolution on which the test will run.

.. code-block:: yaml

  # COMPILATION EFFICIENCY CONFIG
  COMPILATION_EFFICIENCY:
    TEST_NAMES: [toy_prod, toy_prod, toy_prod, toy_slow, toy_slow, toy_slow]
    ARCH_NAMES: [toy_prod, toy_prod, toy_prod, toy_slow, toy_slow, toy_slow]
    NAMES:      [prod_2, prod_4, prod_8, slow_2, slow_4, slow_8]
    PROCESSORS: [2, 4, 8, 2, 4, 8]
    THREADS:    [1, 1, 1, 1, 1, 1]
    SPLITS: 3
    TEST_CONFIG: T42

Run the experiment
------------------

With the model and the tests configured, create and run the workflow:

.. code-block:: bash

  autosubmit create <expid>       # Creates the workflow structure
  nohup autosubmit run <expid> &  # Runs the workflow in the background
  autosubmit monitor <expid>      # Monitor the workflow, or check the logs in <AS_ROOT>/<expid>/logs/

The report
----------

Once the toy runs are complete, the workflow reads the output of every
case, computes the scalability and the efficiency, draws the tables and figures and collects them
into a single PDF report.

The report is located in ``<AS_ROOT>/<expid>/report/report.pdf``. If the PDF is not generated you can
find the LaTeX source in ``<AS_ROOT>/<expid>/report/report.tex``, get the report folder in the right
environment and compile it yourself using ``pdflatex``.

The report always follows the same structure: a glossary, an introduction, the configuration that every test shares,
one section per test that ran and, when enabled, the hardware benchmarks. Each section opens with a
short text that says what it shows, and the :doc:`../examples` page links to reports of the real
models.

