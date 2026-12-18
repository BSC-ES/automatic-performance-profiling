
ReportGenerator usage
=====================

``ReportGenerator.py`` builds the report in two steps. Each call opens the pickled
report object named by ``-O``, adds or modifies one section and writes the object
back; a final call with ``-d`` renders the object into a ``.tex`` file.

Create the object and add sections
----------------------------------

Call the script with the name of the report object and the section you want to add:

.. code-block:: bash

   python ReportGenerator.py -O ../report.pkl \
       --section-title Introduction --section-number 1 -T Introduction.txt

``-n/--section-number`` is kept for compatibility and is not written to the report.
``-T/--text-file`` adds a LaTeX text file as the body of the section.

Adding another call with a different ``--section-title`` appends a new section to
the same object. Use ``-s/--subsection-title`` to add a subsection and
``-ss/--subsubsection-title`` to add one more level:

.. code-block:: bash

   python ReportGenerator.py -O ../report.pkl \
       --section-title "Hardware Benchmarks" --section-number 2

Add images and tables
---------------------

``-i/--add-img`` adds one or more images or image folders (every ``.png`` in the
folder is added); ``-c/--add-csv`` does the same for CSV files or folders:

.. code-block:: bash

   python ReportGenerator.py -O ../report.pkl \
       -S "Hardware Benchmarks" -s "OSU Benchmark" --add-img images/OSU
   python ReportGenerator.py -O ../report.pkl \
       -S "Hardware Benchmarks" -s "STREAM Benchmark" \
       --add-csv images/STREAM/stream_48_fmt.csv

These options change how a table is typeset:

``-r/--rotate-csv``
  Rotate the table to landscape.

``--csv-convert``
  Convert a Paraver ``paramedir`` file (``.pm``) to CSV before adding it.

``-p/--csv-purge``
  Drop the columns that are empty.

``-g/--csv-group-rows``
  Group the rows: a row whose first cell is empty belongs to the group of the row
  above, and a rule separates the groups.

.. code-block:: bash

   python ReportGenerator.py -O ../report.pkl \
       -S "MPI Profile" --add-csv ./48_MPI_call_profile.pm --csv-convert

Images and tables take a caption. ``--add-caption`` accepts a string or the path to
a file:

.. code-block:: bash

   python ${latex_folder}/ReportGenerator.py -O report.pkl \
       -S "Scalability" \
       --add-img ${configuration_name}_scaling.png \
       --add-caption cfg/latex/text/captions/Scalability.txt \
       --add-csv ${configuration_name}_scaling.csv \
       -T cfg/latex/text/Scalability.txt

Add variables to the captions
-----------------------------

The captions can use the variables defined in ``param.cfg``. Register that file
with ``--add-newcommand``:

.. code-block:: bash

   python ${latex_folder}/ReportGenerator.py -O report.pkl --add-newcommand param.cfg

Then a caption such as the following renders with the value of each variable:

.. code-block:: text

   Scalability of ${model} model with ${configuration_name}.

Any other file with variable definitions works the same way.

Set the title and authors
-------------------------

``-t/--report-title`` and ``-A/--report-authors`` write the title page. Authors can
be given all at once or one at a time, one call per author:

.. code-block:: bash

   python ReportGenerator.py -O ../report.pkl --report-title "Report Nemo version 666"
   python ReportGenerator.py -O ../report.pkl --report-authors "Stella V. Paronuzzi Ticco"
   python ReportGenerator.py -O ../report.pkl --report-authors "O. Tinto Primis"

Inspect the object
------------------

``-I/--inspect`` prints to the screen what has been added so far: a map of the
sections, subsections and data of the report.

.. code-block:: bash

   python ReportGenerator.py -O ../report.pkl -I

Render the report
-----------------

Dump the object to a ``.tex`` file with ``-d/--dump-to-file`` and compile it:

.. code-block:: bash

   python ReportGenerator.py -O ./report.pkl -d
   pdflatex file.tex

``--silent`` ignores a file that does not exist instead of failing, and
``-l/--logo-path`` sets the logo of the title page.

Options
-------

.. list-table::
   :header-rows: 1

   * - Option
     - Effect
   * - ``-O/--report-obj``
     - Report object (``.pkl``) to read and write. Required in every call.
   * - ``-S/--section-title``
     - Section to add, or to add data to if it exists.
   * - ``-s/--subsection-title``
     - Subsection of that section.
   * - ``-ss/--subsubsection-title``
     - One level below the subsection.
   * - ``-n/--section-number``
     - Kept for compatibility; not written to the report.
   * - ``-T/--text-file``
     - LaTeX file used as the body of the section.
   * - ``-i/--add-img``
     - Image file, image folder or glob (``.png``) to add. Accepts several.
   * - ``-c/--add-csv``
     - CSV file, folder or glob (``.csv``) to add.
   * - ``--add-caption``
     - Caption of the image or table, as a string or as the path to a file.
   * - ``-r/--rotate-csv``
     - Typeset the table in landscape.
   * - ``--csv-convert``
     - Convert a Paraver ``paramedir`` ``.pm`` file to CSV first.
   * - ``-p/--csv-purge``
     - Drop the empty columns.
   * - ``-g/--csv-group-rows``
     - Group the rows under the row above when their first cell is empty.
   * - ``-t/--report-title``
     - Title of the report.
   * - ``-A/--report-authors``
     - Author of the report; one call per author, or several on one call.
   * - ``--add-newcommand``
     - File with the variables the captions can use (``param.cfg``).
   * - ``-l/--logo-path``
     - Logo of the title page.
   * - ``-I/--inspect``
     - Print the content of the report object.
   * - ``-d/--dump-to-file``
     - Write the ``.tex`` file.
   * - ``--silent``
     - Ignore an added file that does not exist instead of failing.
