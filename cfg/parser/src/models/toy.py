"""TOY performance report (``toy-timing.output``).

The toy writes one report per run: ``#`` comment lines, a CSV summary with one row per component plus
a ``coupler`` and a ``total`` row, and the per-timestep series. Every component of a run lives in the
same file, so the loader picks the row of the component it is asked for.
"""

from __future__ import annotations

from ..splits import aggregate

SUMMARY_COLUMNS = ("component", "ranks", "first_rank", "last_rank", "cells", "cells_per_rank",
                   "mean_step_s", "min_step_s", "max_step_s", "wall_s", "sypd")


def parse_toy_timing(timing_fn: str, component: str) -> dict:
    """Parse the summary row of one component of a TOY report.

    Args:
        timing_fn (str): Path to the ``toy-timing.output`` file.
        component (str): Component whose row is read.

    Returns:
        dict: ``sypd``, the timestep statistics and the number of tasks of the component.

    Raises:
        ValueError: If the file does not report that component.
    """
    row = None
    with open(timing_fn, "r", encoding="utf8") as timing_f:
        for line in timing_f:
            fields = line.rstrip("\n").split(",")
            if len(fields) < len(SUMMARY_COLUMNS) or fields[0] != component:
                continue
            row = fields
            break

    if row is None:
        raise ValueError(f"{timing_fn} has no summary row for the component '{component}'")

    mean_step_s = float(row[6])
    return {
        "sypd": float(row[-1]),
        "avg_ts_time": mean_step_s,
        "ts_per_second": 1 / mean_step_s if mean_step_s > 0 else 0.0,
        "tasks": int(row[1]),
    }


def load(entry, case: str, component: str) -> dict:
    """Parse the reports of one component.

    Every matched file is one split of the case, so the metrics of all of them are averaged.

    Args:
        entry (src.mapping.Input): Mapping entry with the matched files.
        case (str): Case the files belong to.
        component (str): Component the files belong to.

    Returns:
        dict: Component payload merged into the case by the caller.
    """
    payloads = [parse_toy_timing(timing_fn, component) for timing_fn in entry.files]
    return aggregate(payloads)


def load_total(entry, case: str, component: str | None = None) -> dict:
    """Parse the ``total`` row of the toy reports of one case and average its splits.

    The ``total`` row is the case-level metric of the model.

    Args:
        entry (src.mapping.Input): Mapping entry with the matched files.
        case (str): Case the files belong to.
        component (str): Unused, the ``total`` row describes the whole model.

    Returns:
        dict: ``{case: {...}}`` with the case-level payload.
    """
    payloads = [parse_toy_timing(timing_fn, "total") for timing_fn in entry.files]
    return {case: aggregate(payloads)}
