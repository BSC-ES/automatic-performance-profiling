Run APP on a laptop with the TOY model
======================================

``TOY`` is a small MPI/C++ model that ships with the tool (``toy/`` in the repository) so a whole APP
experiment can be run and debugged without an HPC allocation, a model checkout or a release. It runs
a timestep loop over two components (``atmos`` and ``ocean``) that exchange a coupling value, costs
a fixed number of grid sweeps per timestep (``--work``, 200 by default), and writes a performance
report every run.

The experiment below runs on the machine you launch it from, through the reserved ``local``
Autosubmit platform: no scheduler, no remote filesystem, no account.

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

``-local`` tells Autosubmit to take the experiment configuration from a local project instead of
cloning it, and ``-H local`` selects the local platform:

.. code-block:: bash

  autosubmit expid -min -local -H local -d "toy on laptop"

The shipped ``bootstrap.yml`` enables tracing, which needs Extrae and Paraver. On a machine without
them, comment the ``jobs-tracing.yml`` line of ``autosubmit/configuration/bootstrap.yml`` before
creating the workflow; the rest of the report does not need them.

Autosubmit copies the checkout you point at into ``<AS_ROOT>/<expid>/proj/``. Then fill
``<AS_ROOT>/<expid>/conf/minimal.yml``:

.. code-block:: yaml

  CONFIG:
    AUTOSUBMIT_VERSION: 4.1.17
    # One case at a time: a curve measured with the cases running at once measures the
    # oversubscription of the machine, not the model
    MAXWAITINGJOBS: 1
  DEFAULT:
    EXPID: <expid>
    HPCARCH: local
    MODEL: toy
    CUSTOM_CONFIG: '%PROJDIR%/autosubmit/configuration/bootstrap.yml'
  PROJECT:
    PROJECT_TYPE: local
    PROJECT_DESTINATION: auto-performance-profiling
  LOCAL:
    PROJECT_PATH: /path/to/your/auto-performance-profiling

Keep the section names upper case: Autosubmit resolves ``%PROJDIR%`` from ``PROJECT.PROJECT_DESTINATION``
with a case-sensitive lookup, and the lower-case template written by ``-min -local`` makes every
``%PROJDIR%`` fall back to ``proj/project_files``.

Then create the workflow:

.. code-block:: bash

  autosubmit create <expid>
  autosubmit run <expid>
  autosubmit monitor <expid>

Configuration is read from the copy under ``<AS_ROOT>/<expid>/proj/``, and so are the job templates
of ``autosubmit/templates/``. To pick up a change in either, refresh that copy and recreate the
workflow:

.. code-block:: bash

  rm -rf <AS_ROOT>/<expid>/proj/auto-performance-profiling
  autosubmit create <expid>

``cfg/`` and ``toy/`` are read from ``LOCAL.PROJECT_PATH`` (the checkout), because ``LOCAL.yml`` points
``COMMON_PATH_LOCATIONS.PROJECT_ROOT`` there: changes to the parser, the report and the model itself
are picked up by the next run without refreshing anything.

What runs
---------

The ``toy`` model ships the same tests as the other models, sized for a laptop:

* ``STRONGSCALING``: ``T42`` with 2, 4 and 8 processes.
* ``WEAKSCALING``: ``T21``, ``T42`` and ``T85`` with the processes scaled with the grid; disabled by
  default, like in every model.
* ``COMPILATION EFFICIENCY``: the ``toy_prod`` and ``toy_trace`` binaries in one comparison table.
* ``TRACING``: the ``toy_trace`` binary, which is compiled with the Extrae user-function markers
  (needs Extrae and Paraver; see *Create the experiment* to disable it).

Configure the model
-------------------

``autosubmit/configuration/user/model/toy/proj.yml`` sets the components, the steps and the process
counts of every test; the grid of each resolution is a table in
``configurations/model/toy/resolutions.sh``:

.. code-block:: bash

  declare -A toy_resolutions
  toy_resolutions=(
      [atmos_T21]=20000   [ocean_T21]=5000
      [atmos_T42]=80000   [ocean_T42]=20000
      [atmos_T85]=320000  [ocean_T85]=80000
  )

.. list-table:: Main variables
   :header-rows: 1

   * - Variable
     - Meaning
   * - ``MODEL.COMPONENTS``
     - Components of the model. The MPI ranks are split evenly over them, ``atmos`` first.
   * - ``MODEL.ARCH_NAMES``
     - Binaries to compile: ``toy_prod`` and ``toy_trace`` (the same model with the Extrae markers
       compiled in).
   * - ``EXPERIMENT.RESOLUTION``
     - Resolution of the cases that are not weak scaling; a key of ``resolutions.sh``.
   * - ``EXPERIMENT.TEST_STEPS``
     - Timesteps of every case.
   * - ``<TEST>.PROCESSORS``
     - Process counts of the test. Each process sweeps ``grid / component processes`` cells.

The cost of a run is ``work × cells per process`` inner iterations per timestep; the ``--work``
option of the toy (200 by default) is what makes a case finish in a second or in a minute.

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
for the same cores and the fastest case looks like the slowest. Set ``CONFIG.MAXWAITINGJOBS: 1`` in
the experiment configuration (as in the snippet above) so Autosubmit submits one job at a time, and
the curve shows the model.
