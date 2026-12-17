import pytest

from src.splits import aggregate


def test_a_single_payload_is_returned_as_is():
    payload = {"sypd": 9.5, "tasks": 112}

    assert aggregate([payload]) == payload


def test_the_metric_of_every_split_is_averaged_and_kept():
    payloads = [
        {"sypd": 4.0, "tasks": 112, "total_sim_functions_time": {"sbc": 2.0}},
        {"sypd": 6.0, "tasks": 112, "total_sim_functions_time": {"sbc": 4.0}},
    ]

    merged = aggregate(payloads)

    assert merged["sypd"] == pytest.approx(5.0)
    assert merged["total_sim_functions_time"]["sbc"] == pytest.approx(3.0)
    assert merged["splits"] == [{"sypd": 4.0}, {"sypd": 6.0}]


def test_every_scalar_metric_of_a_split_is_kept():
    payloads = [
        {"sypd": 4.0, "ts_per_second": 10.0, "tasks": 112},
        {"sypd": 6.0, "ts_per_second": 20.0, "tasks": 112},
    ]

    merged = aggregate(payloads)

    assert merged["splits"] == [
        {"sypd": 4.0, "ts_per_second": 10.0},
        {"sypd": 6.0, "ts_per_second": 20.0},
    ]


def test_an_already_concatenated_payload_contributes_one_value_per_report():
    payloads = [
        {"time": 5.0, "splits": [{"time": 4.0}, {"time": 6.0}]},
        {"time": 8.0},
    ]

    merged = aggregate(payloads)

    assert merged["time"] == pytest.approx(6.5)
    assert merged["splits"] == [{"time": 4.0}, {"time": 6.0}, {"time": 8.0}]


def test_the_number_of_tasks_is_not_averaged(capsys):
    merged = aggregate([{"tasks": 112, "sypd": 1.0}, {"tasks": 224, "sypd": 2.0}])

    assert merged["tasks"] == 112
    assert "different tasks" in capsys.readouterr().out
