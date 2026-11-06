"""Read one selected workbook in a short-lived process. Keep Excel dependencies out of the MCP server."""
import json
import sys
from pathlib import Path

def run():
    from model_lookup import lookup
    path, metric, year, basis = json.load(sys.stdin.buffer)
    result = dict(lookup(Path(path), [metric], year, basis))[metric]
    sys.stdout.buffer.write(json.dumps(result, allow_nan=False).encode("ascii"))

if __name__ == "__main__":
    run()
