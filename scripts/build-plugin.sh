#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PLUGIN="$ROOT/plugin"

python3 - <<'PY'
import json
from pathlib import Path

plugin = Path("plugin")
index = plugin / "index.js"
source = index.read_text()
lines = source.splitlines()

# The plugin's canonical logic lives in index.js below the two generated
# constants. Drop the old generated header and rebuild it from the source
# dashboard + stylesheet.
i = 0
while i < len(lines) and (
    lines[i].startswith("const DASHBOARD_HTML = ")
    or lines[i].startswith("const DASHBOARD_CSS = ")
):
    i += 1
logic = "\n".join(lines[i:]).lstrip("\n")

html = (plugin / "dashboard.html").read_text()
css = (plugin / "style.css").read_text()

out = "const DASHBOARD_HTML = " + json.dumps(html) + ";\n"
out += "const DASHBOARD_CSS = " + json.dumps(css) + ";\n\n"
out += logic
index.write_text(out)
print(f"built {index} ({len(out)} bytes)")
PY

node --check "$PLUGIN/index.js"
echo "plugin bundle ok"
