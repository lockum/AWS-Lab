#!/usr/bin/env python3
"""Parse AWS CloudWatch DescribeAlarms XML response into a clean CLI table."""

import sys
import xml.etree.ElementTree as ET

NS = {"cw": "http://monitoring.amazonaws.com/doc/2010-08-01/"}


def main() -> None:
    raw = sys.stdin.read().strip()
    if not raw:
        print("No alarm XML received.")
        sys.exit(1)

    root = ET.fromstring(raw)
    members = root.findall(".//cw:MetricAlarms/cw:member", NS)

    print(f"{'AlarmName':<48} | {'Metric':<25} | {'State':<17} | Reason")
    print("-" * 125)
    for member in members:
        name = member.findtext("cw:AlarmName", "", NS)
        metric = member.findtext("cw:MetricName", "", NS)
        state = member.findtext("cw:StateValue", "", NS)
        reason = member.findtext("cw:StateReason", "", NS)
        print(f"{name:<48} | {metric:<25} | {state:<17} | {reason}")


if __name__ == "__main__":
    main()
