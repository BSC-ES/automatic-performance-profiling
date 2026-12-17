"""The traced user functions are reported as one row per function and case."""

import csv

import pytest

from src import plotting
from src.curation import (
    function_counter_plot,
    function_mpi_share_plot,
    generate_most_expensive_function_summary_data,
    generate_weakscaling_data,
    multiexperiment_comparison,
    tracking_counter_scalability,
    tracking_mpi_scalability,
    weakscaling_plot,
)


class FakeExperiment:
    """Minimal experiment data, with the fields the summary reads."""

    def __init__(self, data, components=("nemo",), name="build"):
        self.data = data
        self.components = list(components)
        self.cases = list(data)
        self.experiment_name = name

    def __getitem__(self, item):
        return self.data[item]


def test_the_comparison_header_keeps_one_column_per_build():
    # The header is a row of the csv, so a comma inside a column name would split it in
    # two and leave the table with more columns than values
    experiments = [
        FakeExperiment(
            {"case_1": {"total_resources": "112", "sypd": 1.0}}, name="go"
        ),
        FakeExperiment(
            {"case_1": {"total_resources": "112", "sypd": 1.2}}, name="march"
        ),
    ]

    rows = [
        [cell.strip() for cell in row]
        for row in csv.reader(multiexperiment_comparison(experiments).text.splitlines())
    ]

    assert rows[0] == [
        "Resources",
        "go SYPD (simulated years per day)",
        "march SYPD (simulated years per day) (diff vs go in %)",
    ]
    assert len(rows[1]) == len(rows[0])


def test_a_split_without_the_metric_does_not_break_the_comparison():
    experiments = [
        FakeExperiment(
            {"case_1": {"total_resources": "112", "sypd": 1.0,
                        "splits": [{"ts_per_second": 5.0}]}},
            name="go",
        ),
        FakeExperiment(
            {"case_1": {"total_resources": "112", "sypd": 1.2,
                        "splits": [{"ts_per_second": 6.0}]}},
            name="march",
        ),
    ]

    assert "±" not in multiexperiment_comparison(experiments).text


def test_a_function_missing_from_a_case_is_dashed(tmp_path):
    experiment = FakeExperiment(
        {
            "case_a": {
                "components": {
                    "nemo": {
                        "fastest_ts_time": "10.0",
                        "fastest_ts_functions_time": {"dyn": 5.0, "io": 2.0},
                    }
                }
            },
            "case_b": {
                "components": {
                    "nemo": {
                        "fastest_ts_time": "10.0",
                        "fastest_ts_functions_time": {"io": 4.0},
                    }
                }
            },
        }
    )
    out_file = tmp_path / "summary.csv"

    generate_most_expensive_function_summary_data(experiment, str(out_file))

    rows = list(csv.reader(out_file.open()))
    assert rows[0] == [
        "function_name",
        "case_a (%)",
        "case_b (%)",
    ]
    assert rows[1:] == [["dyn", "50.00", "-"], ["io", "20.00", "40.00"]]


def test_the_mpi_table_holds_one_row_per_function_and_case():
    experiment = FakeExperiment(
        {
            case: {
                "components": {
                    "nemo": {
                        "counters": {
                            "MPIcallprofile": {
                                "func_1": {
                                    "names": [
                                        "Outside_MPI", "MPI_Recv", "MPI_Waitall",
                                    ],
                                    "Average": average,
                                }
                            }
                        }
                    }
                }
            }
            for case, average in (
                ("trace_1", [78.08, 0.0, 15.38]),
                ("trace_2", [59.38, 0.0, 32.34]),
            )
        }
    )
    experiment.base_case = "trace_1"

    log = tracking_mpi_scalability(experiment, "nemo", ["func_1"])

    assert list(csv.reader(log.text.splitlines())) == [
        [
            "User function", "Case",
            "Outside_MPI (%)", "MPI_Waitall (%)",
        ],
        ["func_1", "trace_1", "78.08", "15.38"],
        ["", "trace_2", "59.38", "32.34"],
    ]


def test_the_counter_table_holds_one_row_per_function_and_case():
    experiment = FakeExperiment(
        {
            "trace_1": {
                "components": {
                    "nemo": {
                        "counters": {
                            "IPC": {"func_1": {"Average": [1.66]}},
                            "PAPI_TOT_CYC": {"func_1": {"Average": [269560112.24]}},
                        }
                    }
                }
            },
            "trace_2": {
                "components": {
                    "nemo": {
                        "counters": {"IPC": {"func_1": {"Average": [2.13]}}}
                    }
                }
            },
        }
    )
    experiment.base_case = "trace_1"

    log = tracking_counter_scalability(experiment, "nemo", ["func_1"])

    assert list(csv.reader(log.text.splitlines())) == [
        [
            "User function", "Case",
            "IPC", "TOT_CYC",
        ],
        ["func_1", "trace_1", "1.66", "2.696e+08"],
        ["", "trace_2", "2.13", ""],
    ]


def test_the_two_figures_are_written_for_each_component(tmp_path):
    experiment = FakeExperiment(
        {
            case: {
                "components": {
                    "nemo": {
                        "tasks": tasks,
                        "counters": {
                            "Time": {"func_1": {"Average": [10.0]}},
                            "MPIcallprofile": {
                                "func_1": {
                                    "names": ["Outside_MPI", "MPI_Waitall"],
                                    "Average": [78.08, 21.92],
                                }
                            },
                            "IPC": {"func_1": {"Average": [1.66]}},
                            "PAPI_L3_TCM": {"func_1": {"Average": [10.76]}},
                        },
                    }
                }
            }
            for case, tasks in (("trace_1", 112), ("trace_2", 224))
        }
    )
    experiment.base_case = "trace_1"

    function_mpi_share_plot(experiment, str(tmp_path / "mpi.png"))
    function_counter_plot(experiment, str(tmp_path / "counters.png"))

    expected = (
        "nemo_mpi.png",
        "nemo_counters_IPC.png",
        "nemo_counters_PAPI_L3_TCM.png",
    )
    for name in expected:
        assert (tmp_path / name).stat().st_size > 0


def test_weakscaling_plot_writes_model_and_component_figures(tmp_path):
    experiments = [
        FakeExperiment(
            {
                case: {
                    "tasks": tasks,
                    "total_resources": tasks,
                    "ts_per_second": 1.0,
                    "components": {
                        "nemo": {
                            "tasks": tasks,
                            "total_resources": tasks,
                            "ts_per_second": 1.0,
                        }
                    },
                }
            },
            components=("nemo",),
            name=case,
        )
        for case, tasks in (("case_1", 1), ("case_2", 2))
    ]

    weakscaling_plot(experiments, str(tmp_path / "weakscaling.png"))
    weakscaling_plot(experiments, str(tmp_path / "nemo_weakscaling.png"), "nemo")

    assert (tmp_path / "weakscaling.png").stat().st_size > 0
    assert (tmp_path / "nemo_weakscaling.png").stat().st_size > 0


def test_the_weakscaling_table_shows_the_split_deviation():
    experiments = [
        FakeExperiment(
            {
                case: {
                    "tasks": tasks,
                    "total_resources": tasks,
                    "ts_per_second": 10.0,
                    "components": {
                        "nemo": {
                            "tasks": tasks,
                            "grid_points": 1000,
                            "resolution": "T21",
                            "ts_per_second": 10.0,
                            **({"splits": [{"ts_per_second": 8.0},
                                            {"ts_per_second": 12.0}]}
                               if splits else {}),
                        }
                    },
                }
            },
            components=("nemo",),
            name=case,
        )
        for case, tasks, splits in (("case_1", 1, True), ("case_2", 2, False))
    ]

    rows = [
        [cell.strip() for cell in row]
        for row in csv.reader(generate_weakscaling_data(experiments, "nemo").text.splitlines())
    ]

    assert rows[0] == ["Config", "MPI Tasks", "Resolution",
                       "Timesteps per second (1/s)", "Grid points"]
    assert rows[1][3] == "10.00 ± 2.00"
    assert rows[2][3] == "10.00"


def test_the_weakscaling_plot_draws_the_split_error_bars(tmp_path, monkeypatch):
    error_bars = []
    monkeypatch.setattr(
        plotting.plt, "errorbar",
        lambda *args, **kwargs: error_bars.append(kwargs),
    )
    experiments = [
        FakeExperiment(
            {
                case: {
                    "tasks": tasks,
                    "total_resources": tasks,
                    "ts_per_second": 1.0,
                    "components": {
                        "nemo": {
                            "tasks": tasks,
                            "total_resources": tasks,
                            "ts_per_second": 1.0,
                            "splits": [{"ts_per_second": 0.9}, {"ts_per_second": 1.1}],
                        }
                    },
                }
            },
            components=("nemo",),
            name=case,
        )
        for case, tasks in (("case_1", 1), ("case_2", 2))
    ]

    weakscaling_plot(experiments, str(tmp_path / "nemo_weakscaling.png"), "nemo")

    assert len(error_bars) == 1
    assert error_bars[0]["yerr"] == pytest.approx([0.1, 0.1])
