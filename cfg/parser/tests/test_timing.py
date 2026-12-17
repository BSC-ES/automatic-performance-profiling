"""The collected JSON is the only input of the reporter and the comparator."""

from src.timing import TimingInformation


def test_the_saved_json_loads_back_with_the_same_data(tmp_path):
    experiment = TimingInformation(experiment_name="BENCH", components=["nemo"])
    experiment.add_component("bench_1", "nemo", {"tasks": 112, "sypd": 9.5})
    experiment.finalize()

    experiment.save_json(str(tmp_path / "BENCH"))
    loaded = TimingInformation()
    loaded.load_json(str(tmp_path / "BENCH.json"))

    assert loaded.cases == ["bench_1"]
    assert loaded.components == ["nemo"]
    assert loaded.data["bench_1"]["sypd"] == 9.5


def test_the_case_splits_get_the_slowest_component_ts_per_second():
    experiment = TimingInformation(experiment_name="BENCH", components=["oifs", "nemo"])
    experiment.add_component("bench_1", "oifs", {
        "tasks": 2,
        "ts_per_second": 5.0,
        "splits": [{"ts_per_second": 4.0}, {"ts_per_second": 6.0}],
    })
    experiment.add_component("bench_1", "nemo", {
        "tasks": 1,
        "ts_per_second": 9.0,
        "splits": [{"ts_per_second": 8.0}, {"ts_per_second": 7.0}],
    })
    experiment.add_case({"bench_1": {
        "sypd": 1.0,
        "splits": [{"sypd": 10.0}, {"sypd": 12.0}],
    }})
    experiment.finalize()

    assert experiment.data["bench_1"]["ts_per_second"] == 5.0
    assert experiment.data["bench_1"]["splits"] == [
        {"sypd": 10.0, "ts_per_second": 4.0},
        {"sypd": 12.0, "ts_per_second": 6.0},
    ]


def test_the_case_splits_are_built_from_the_components_when_there_are_none():
    experiment = TimingInformation(experiment_name="BENCH", components=["oifs", "nemo"])
    experiment.add_component("bench_1", "oifs", {
        "tasks": 2,
        "ts_per_second": 5.0,
        "splits": [{"ts_per_second": 4.0}, {"ts_per_second": 6.0}],
    })
    experiment.add_component("bench_1", "nemo", {
        "tasks": 1,
        "ts_per_second": 9.0,
        "splits": [{"ts_per_second": 8.0}, {"ts_per_second": 7.0}],
    })
    experiment.finalize()

    assert experiment.data["bench_1"]["splits"] == [
        {"ts_per_second": 4.0},
        {"ts_per_second": 6.0},
    ]
