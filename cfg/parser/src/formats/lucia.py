"""LUCIA coupling report (``lucia_lite_results/table.csv``)."""

from ..splits import aggregate


def _load_table(filename: str) -> dict:
    """Parse one LUCIA coupling table into the case-level payload."""
    import pandas as pd

    case_data = {"components": {}}
    lucia_df = pd.read_csv(filename)
    for _, row in lucia_df.iterrows():
        component_name = row["component_name"]
        if component_name == "oceanx":
            component_name = "nemo"
        elif component_name == "OpenIFS":
            component_name = "oifs"

        if component_name == "Coupled":
            case_data.update(row[1:].to_dict())
            case_data["SYPD"] = case_data["sypd"]
        else:
            case_data["components"][component_name] = row[1:].to_dict()
            case_data["components"][component_name]["SYPD"] = (
                case_data["components"][component_name]["sypd"]
            )

    return case_data


def load(entry, case: str, component: str) -> dict:
    """Parse the LUCIA coupling tables of one case and average its repetitions.

    The ``Coupled`` row becomes the case-level values (``sypd``, ``SYPD`` and the
    coupling costs), while every other row is a component of the case. Multiple files
    are the splits of the case and are averaged by :func:`src.splits.aggregate`.

    Args:
        entry (src.mapping.Input): Mapping entry with the matched files.
        case (str): Case the files belong to.
        component (str): Unused, LUCIA describes every component at once.

    Returns:
        dict: Case-level payload including the ``components`` section.
    """
    payloads = [_load_table(filename) for filename in entry.files]
    return {case: aggregate(payloads)}
