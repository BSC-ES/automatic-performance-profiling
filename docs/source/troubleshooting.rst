Troubleshooting
===============

A configuration change has no effect
------------------------------------

The workflow loads its configuration in a fixed order, documented in the
:ref:`Autosubmit configuration` section: later files win, and a file that is not in
the ``CUSTOM_CONFIG`` list of ``bootstrap.yml`` is never read. The common cases:

* ``autosubmit/configuration/core/jobs/platform/HPCARCH/jobs.yml`` is a leftover of
  an older layout and is **never loaded**. The platform settings belong in
  ``autosubmit/configuration/core/platforms/HPCARCH.yml``.
* ``conf/metadata/experiment_data.yml`` of the experiment is the resolved
  configuration that Autosubmit dumps when the workflow is created. Editing it
  changes nothing; edit the file the value comes from and rerun
  ``autosubmit create <expid>``.
* A test only runs when its ``jobs-<test>.yml`` line is uncommented in
  ``bootstrap.yml`` **and** the test is enabled in ``APP_TESTS`` (the defaults keep
  every test disabled). ``HW_BENCHMARKS`` is the exception: it is gated by
  ``HW_BENCHMARKS.OSU.ENABLED`` and ``HW_BENCHMARKS.STREAM.ENABLED`` in
  ``user/common.yml``.
* A ``FOR`` job has to be complete, ``FILE`` included, in the file that defines it.
  A later file that redefines a ``FOR`` job without its ``FILE`` drops the job from
  the workflow rather than failing, so the job never appears.

Contact
-------

Before contacting us, please make sure you have read the documentation and checked the :ref:`Known-Issues`.

Reported problems, and the ones we already fixed, are listed in the `GitHub issue tracker
<https://github.com/BSC-ES/automatic-performance-profiling/issues>`_. Check it before opening a new
issue, and open one there if your problem is not listed yet.

If you still have questions/issues, please contact us at `roc.salvador@bsc.es <roc.salvador@bsc.es>`_.
