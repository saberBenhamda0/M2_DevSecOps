#!/usr/bin/env python3
"""Merge the scanner outputs in <reports_dir> into one HTML audit report.

Usage: generate_report.py <reports_dir> <output.html>
Run with the venv that has jinja2: /opt/security-tools/bin/python generate_report.py ...
Every input is optional: a missing file just shows the tool as "not run".
"""
import json
import os
import sys
import xml.etree.ElementTree as ET
from datetime import datetime, timezone
from pathlib import Path

from jinja2 import Environment

MAX_ROWS = 20
SEV_ORDER = {"CRITICAL": 0, "HIGH": 1, "MEDIUM": 2, "LOW": 3, "UNKNOWN": 4}


def load_json(path):
    try:
        with open(path, encoding="utf-8") as fh:
            return json.load(fh)
    except (OSError, ValueError):
        return None


def read_text(path):
    try:
        return Path(path).read_text(encoding="utf-8", errors="replace")
    except OSError:
        return None


def section(name, status, summary, headers=None, rows=None):
    return {"name": name, "status": status, "summary": summary,
            "headers": headers or [], "rows": rows or []}


def not_run(name):
    return section(name, "skipped", "Not run (no report found).")


# ---------------------------------------------------------------- loaders
def gitleaks(d):
    data = load_json(d / "gitleaks.json")
    if data is None:
        return not_run("Secrets scan - Gitleaks")
    data = data or []
    rows = [[f.get("RuleID", ""), f.get("File", ""), f.get("StartLine", "")] for f in data[:MAX_ROWS]]
    return section("Secrets scan - Gitleaks", "fail" if data else "pass",
                   f"{len(data)} potential secret(s) found.", ["Rule", "File", "Line"], rows)


def semgrep(d):
    data = load_json(d / "semgrep.json")
    if data is None:
        return not_run("SAST - Semgrep")
    results = data.get("results", [])
    counts = {}
    for r in results:
        sev = r.get("extra", {}).get("severity", "INFO")
        counts[sev] = counts.get(sev, 0) + 1
    order = {"ERROR": 0, "WARNING": 1, "INFO": 2}
    results.sort(key=lambda r: order.get(r.get("extra", {}).get("severity", "INFO"), 3))
    rows = [[r.get("extra", {}).get("severity", ""), r.get("check_id", "").split(".")[-1],
             f'{r.get("path", "")}:{r.get("start", {}).get("line", "")}'] for r in results[:MAX_ROWS]]
    status = "fail" if counts.get("ERROR") else ("warn" if results else "pass")
    summary = ", ".join(f"{k}: {v}" for k, v in sorted(counts.items())) or "No findings."
    return section("SAST - Semgrep", status, summary, ["Severity", "Rule", "Location"], rows)


def trivy(d, fname, title):
    data = load_json(d / fname)
    if data is None:
        return not_run(title)
    vulns, secrets = [], 0
    for res in data.get("Results", []) or []:
        for v in res.get("Vulnerabilities", []) or []:
            v["_target"] = res.get("Target", "")
            vulns.append(v)
        secrets += len(res.get("Secrets", []) or [])
    counts = {}
    for v in vulns:
        counts[v.get("Severity", "UNKNOWN")] = counts.get(v.get("Severity", "UNKNOWN"), 0) + 1
    vulns.sort(key=lambda v: SEV_ORDER.get(v.get("Severity", "UNKNOWN"), 9))
    rows = [[v.get("Severity", ""), v.get("VulnerabilityID", ""), v.get("PkgName", ""),
             v.get("InstalledVersion", ""), v.get("FixedVersion", "") or "-"] for v in vulns[:MAX_ROWS]]
    status = "fail" if counts.get("CRITICAL") or secrets else ("warn" if vulns else "pass")
    summary = ", ".join(f"{k}: {v}" for k, v in sorted(counts.items(), key=lambda kv: SEV_ORDER.get(kv[0], 9)))
    summary = (summary or "No HIGH/CRITICAL vulnerabilities.") + (f" | secrets: {secrets}" if secrets else "")
    return section(title, status, summary, ["Severity", "ID", "Package", "Installed", "Fixed in"], rows)


def checkov(d):
    data = load_json(d / "checkov" / "results_json.json")
    if data is None:
        return not_run("IaC scan - Checkov")
    blocks = data if isinstance(data, list) else [data]
    passed = failed = 0
    rows = []
    for b in blocks:
        s = b.get("summary", {})
        passed += s.get("passed", 0)
        failed += s.get("failed", 0)
        for c in b.get("results", {}).get("failed_checks", []):
            rows.append([c.get("check_id", ""), c.get("check_name", ""), c.get("file_path", "")])
    return section("IaC scan - Checkov", "warn" if failed else "pass",
                   f"{passed} passed, {failed} failed.", ["Check", "Description", "File"], rows[:MAX_ROWS])


def snyk(d):
    data = load_json(d / "snyk-code.json")
    if data is None:
        return None  # optional tool: omit when not run
    try:
        n = len(data["runs"][0]["results"])
    except (KeyError, IndexError, TypeError):
        n = 0
    return section("SAST - Snyk Code", "warn" if n else "pass", f"{n} issue(s). Full SARIF is in snyk-code.json.")


def terraform(d):
    data = load_json(d / "terraform-validate.json")
    if data is None:
        return not_run("Terraform validate")
    ok = data.get("valid", False)
    return section("Terraform validate", "pass" if ok else "fail",
                   "Configuration is valid." if ok else
                   f'{data.get("error_count", 0)} error(s), {data.get("warning_count", 0)} warning(s).')


def pytest_results(d):
    p = d / "pytest.xml"
    if not p.exists():
        return not_run("Unit tests - pytest")
    try:
        root = ET.parse(p).getroot()
        suite = root if root.tag == "testsuite" else root.find("testsuite")
        tests, fails = int(suite.get("tests", 0)), int(suite.get("failures", 0)) + int(suite.get("errors", 0))
    except (ET.ParseError, AttributeError, ValueError):
        return section("Unit tests - pytest", "warn", "Could not parse pytest.xml.")
    return section("Unit tests - pytest", "fail" if fails else "pass", f"{tests} test(s), {fails} failed.")


def sbom(d):
    data = load_json(d / "sbom.cdx.json")
    if data is None:
        return not_run("SBOM - Syft")
    return section("SBOM - Syft", "pass", f'{len(data.get("components", []))} component(s) (CycloneDX + SPDX archived).')


def cosign(d):
    status = read_text(d / "cosign-status.txt")
    if not status:
        return section("Image signature - Cosign", "skipped", "Image was not signed in this run.")
    return section("Image signature - Cosign", "pass", status.strip())


def kube_bench(d):
    txt = read_text(d / "kube-bench.txt")
    if txt is None:
        return not_run("Cluster compliance - kube-bench (CIS)")
    p, f, w = txt.count("[PASS]"), txt.count("[FAIL]"), txt.count("[WARN]")
    score = f"{100 * p / (p + f):.0f}%" if (p + f) else "n/a"
    return section("Cluster compliance - kube-bench (CIS)", "warn" if f else "pass",
                   f"PASS {p} | FAIL {f} | WARN {w} | score (pass / pass+fail): {score}")


def prowler(d):
    pdir = d / "prowler"
    if not pdir.exists():
        return None  # optional
    fails = total = 0
    for f in pdir.glob("*.ocsf.json"):
        data = load_json(f)
        if isinstance(data, list):
            total += len(data)
            fails += sum(1 for x in data if str(x.get("status_code", "")).upper() == "FAIL")
    return section("AWS compliance - Prowler", "warn" if fails else "pass",
                   f"{fails} failed of {total} finding(s). Full HTML report is in the prowler/ folder.")


# ---------------------------------------------------------------- rendering
TEMPLATE = """<!doctype html>
<html lang="en"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>DevSecOps audit report - {{ job }} #{{ build }}</title>
<style>
:root{--bg:#fff;--fg:#1d2330;--mut:#5b6473;--card:#f5f7fa;--line:#dde2ea;
--pass:#1a7f4b;--warn:#a15c00;--fail:#b3261e;--skip:#6b7280}
@media (prefers-color-scheme:dark){:root{--bg:#12151c;--fg:#e6e9ef;--mut:#9aa3b2;--card:#1b2029;--line:#2c3340;
--pass:#4cc38a;--warn:#e8a54b;--fail:#f2837c;--skip:#8b93a1}}
body{font:15px/1.5 system-ui,sans-serif;background:var(--bg);color:var(--fg);margin:0;padding:24px 16px}
main{max-width:1000px;margin:0 auto}
h1{font-size:22px;margin:0 0 4px}h2{font-size:17px;margin:28px 0 8px}
.meta{color:var(--mut);font-size:13px;margin-bottom:20px;overflow-wrap:anywhere}
table{width:100%;border-collapse:collapse;margin:8px 0}
th,td{text-align:left;padding:7px 10px;border-bottom:1px solid var(--line);vertical-align:top;overflow-wrap:anywhere}
th{color:var(--mut);font-weight:600;font-size:13px}
.badge{font-weight:600;font-size:12px;text-transform:uppercase}
.pass{color:var(--pass)}.warn{color:var(--warn)}.fail{color:var(--fail)}.skipped{color:var(--skip)}
.card{background:var(--card);border:1px solid var(--line);border-radius:8px;padding:4px 14px 10px;margin-bottom:14px}
.sum{color:var(--mut);margin:0 0 6px}
.scroll{overflow-x:auto}
</style></head><body><main>
<h1>DevSecOps audit report</h1>
<div class="meta">{{ job }} #{{ build }} &middot; {{ when }}{% if image %} &middot; image <code>{{ image }}</code>{% endif %}</div>

<h2>Overview</h2>
<div class="card scroll"><table>
<tr><th>Control</th><th>Status</th><th>Result</th></tr>
{% for s in sections %}<tr><td>{{ s.name }}</td>
<td><span class="badge {{ s.status }}">{{ s.status }}</span></td><td>{{ s.summary }}</td></tr>{% endfor %}
</table></div>

{% for s in sections if s.rows %}
<h2>{{ s.name }}</h2>
<div class="card scroll"><p class="sum">{{ s.summary }} Showing up to {{ max_rows }} rows.</p>
<table><tr>{% for h in s.headers %}<th>{{ h }}</th>{% endfor %}</tr>
{% for r in s.rows %}<tr>{% for c in r %}<td>{{ c }}</td>{% endfor %}</tr>{% endfor %}
</table></div>
{% endfor %}
</main></body></html>
"""


def main():
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    d, out = Path(sys.argv[1]), Path(sys.argv[2])

    sections = [
        gitleaks(d), semgrep(d), trivy(d, "trivy-fs.json", "Dependencies - Trivy (filesystem)"),
        checkov(d), snyk(d), terraform(d), pytest_results(d),
        trivy(d, "trivy-image.json", "Container image - Trivy"), sbom(d), cosign(d),
        kube_bench(d), prowler(d),
    ]
    sections = [s for s in sections if s]

    html = Environment(autoescape=True).from_string(TEMPLATE).render(
        sections=sections,
        job=os.environ.get("JOB_NAME", "local"),
        build=os.environ.get("BUILD_NUMBER", "0"),
        image=os.environ.get("IMAGE_REF", ""),
        when=datetime.now(timezone.utc).strftime("%Y-%m-%d %H:%M UTC"),
        max_rows=MAX_ROWS,
    )
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(html, encoding="utf-8")
    print(f"Report written to {out}")


if __name__ == "__main__":
    main()
