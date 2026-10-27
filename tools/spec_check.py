#!/usr/bin/env python3
"""Spec package checks and the verification report.

    python3 tools/spec_check.py           structure checks only -> 05_structure_validation.json
    python3 tools/spec_check.py --run     also runs every automated suite, then records evidence in
                                          04_test_case_catalog.json and writes reports/verification_report.md

Rules (02 §5, TC-SYS-009):
- A case is PASS only when automated evidence for it ran and passed. UNIT cases can become PASS here.
- INTEGRATION and DEVICE cases stay NOT_RUN: partial evidence (domain replay, emulator adapter tests) is listed
  next to them but never turns them into PASS.
- KNOWN_LIMITATION cases are never counted toward requirement conformance.
- Structure checks and functional results are reported separately.
"""
import datetime
import glob
import json
import os
import re
import subprocess
import sys
import xml.etree.ElementTree as ET
from collections import Counter, defaultdict

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TODAY = datetime.date.today().isoformat()


def path(*p):
    return os.path.join(ROOT, *p)


def load_json(rel):
    with open(path(rel), encoding="utf-8") as f:
        return json.load(f)


# Evidence that is not a shared scenario: (runner, suite) pairs.
COMPONENT = {
    "TC-CFG-001": [("swift", "DefaultConfig"), ("kotlin", "DefaultConfigTest")],
    "TC-CFG-006": [("swift", "SettingsValidationTests"), ("kotlin", "DefaultConfigTest")],
    "TC-CLS-001": [("swift", "ClassifierFixtures"), ("kotlin", "ClassifierTest")],
    "TC-CLS-002": [("swift", "ClassifierFixtures"), ("kotlin", "ClassifierTest")],
    "TC-CLS-003": [("swift", "ClassifierFixtures"), ("kotlin", "ClassifierTest")],
    "TC-CLS-004": [("swift", "ClassifierFixtures"), ("kotlin", "ClassifierTest")],
    "TC-CLS-005": [("swift", "ClassifierFixtures"), ("kotlin", "ClassifierTest")],
    "TC-CLS-006": [("swift", "ClassifierFixtures"), ("kotlin", "ClassifierTest")],
    "TC-CLS-007": [("swift", "ClassifierFixtures"), ("kotlin", "ClassifierTest")],
    "TC-SYS-004": [("swift", "Diagnostics"), ("kotlin", "DiagnosticLogTest"), ("swift", "EngineIntegration")],
    "TC-SYS-009": [("python", "spec_check_tests")],
    "TC-SYS-010": [("replay", "MATCH"), ("swift", "Properties"), ("kotlin", "PropertyTest")],
}

# Extra regressions supplement, rather than replace, each platform's required scenario coverage.
ENGINE_REGRESSIONS = {
    "TC-REC-004": [("swift", "EngineIntegration.invalidBrightnessNeverCreatesToken")],
    "TC-REC-010": [("swift", "EngineIntegration.concurrentEnginesGrantOneWrite")],
}

# Adapter-level evidence for INTEGRATION cases. Listed, never promoted to PASS.
PARTIAL = {
    "TC-CFG-008": [("swift", "EngineIntegration"),
                   ("android", "pendingBrightnessTestBlocksAutomaticSessionAndSurvivesReset")],
    "TC-REC-007": [("swift", "EngineIntegration.writeWithoutAckBecomesRecovery"),
                   ("swift", "EngineIntegration.delayedAppWriteKeepsRecoveryLedger"),
                   ("swift", "EngineIntegration.invalidAcknowledgementKeepsRecoveryLedger")],
    "TC-REC-013": [("android", "autoBrightnessIsSwitchedBackWithConsent")],
    "TC-REC-014": [("android", "autoBrightnessWithoutConsentIsLeftAlone")],
    "TC-REC-016": [("android", "userChangeIsKept")],
    "TC-REC-017": [("android", "userChangeIsKept")],
    "TC-REC-018": [("android", "revokedPermissionNeedsRecovery")],
    "TC-REC-020": [("android", "newProcessRestoresWhenInstagramIsGone"), ("swift", "EngineIntegration.restoreAfterProcessRestart")],
    "TC-REC-021": [("swift", "EngineIntegration.rebootLeavesRecoveryToTheUser")],
    "TC-REC-026": [("swift", "EngineIntegration.writeWithoutAckBecomesRecovery"),
                   ("swift", "EngineIntegration.failedTestRestoreRetainsBaselineUntilReadBackConfirms"),
                   ("android", "failedBrightnessTestRestoreKeepsBaseline")],
    "TC-REC-028": [("swift", "EngineIntegration.staleTokenIsRefused")],
    "TC-IOS-018": [("swift", "EngineIntegration.foreignLedgerIsDiscarded")],
    "TC-SYS-003": [("swift", "EngineIntegration.diagnosticRetention")],
    "TC-SYS-006": [("swift", "EngineIntegration.unknownLedgerSchemaBlocksDimming"),
                   ("swift", "EngineIntegration.failedQueryIsNotAnEmptyLedger")],
}


# ---------------------------------------------------------------- structure

def parse_markdown_cases(md):
    cases = {}
    for block in re.split(r"\n#### ", md)[1:]:
        head = block.split("\n")[0]
        cid, title = head.split(" · ", 1)
        meta = re.search(r"`(\w+)` · `(\w+)` · `(\w+)` · `(\w+)`", block)
        req = re.search(r"요구사항: (.*)", block).group(1).strip()
        exp = re.search(r"예상 상태: `(.*)`", block).group(1)
        if cid in cases:
            raise ValueError(f"duplicate markdown case id {cid}")
        cases[cid] = {"title": title.strip(), "meta": meta.groups(), "requirements": [r.strip() for r in req.split(",")],
                      "expected": exp}
    return cases


def expected_text(states):
    return ", ".join(states) if states else "상태 강제 없음; 아래 검증 조건 확인"


def structure_checks():
    problems = []
    catalog = load_json("04_test_case_catalog.json")
    config = load_json("03_default_config.json")
    with open(path("01_functional_spec.md"), encoding="utf-8") as f:
        spec = f.read()
    with open(path("02_state_machine_test_spec.md"), encoding="utf-8") as f:
        test_md = f.read()
    cases = catalog["cases"]
    ids = [c["id"] for c in cases]
    for cid, n in Counter(ids).items():
        if n > 1:
            problems.append(f"duplicate case id {cid}")
    states = set(catalog["states"])
    frs = set(re.findall(r"\| (FR-\d\d) \|", spec))
    try:
        md_cases = parse_markdown_cases(test_md)
    except ValueError as error:
        problems.append(str(error))
        md_cases = {}
    for c in cases:
        if not set(c["expectedStates"]) <= states:
            problems.append(f"{c['id']}: unknown state {set(c['expectedStates']) - states}")
        if not set(c["requirements"]) <= frs:
            problems.append(f"{c['id']}: unknown requirement {set(c['requirements']) - frs}")
        m = md_cases.get(c["id"])
        if m is None:
            problems.append(f"{c['id']}: missing in 02 markdown")
            continue
        if m["meta"] != (c["platform"], c["layer"], c["priority"], c["classification"]):
            problems.append(f"{c['id']}: metadata differs between 02 and 04")
        if m["requirements"] != c["requirements"]:
            problems.append(f"{c['id']}: requirements differ between 02 and 04")
        if m["expected"] != expected_text(c["expectedStates"]):
            problems.append(f"{c['id']}: expected states differ between 02 and 04")
        if m["title"] != c["title"]:
            problems.append(f"{c['id']}: title differs between 02 and 04")
    if set(md_cases) - set(ids):
        problems.append(f"in 02 but not in 04: {sorted(set(md_cases) - set(ids))}")
    sections = re.findall(r"^### 6\.(\d+)\. ", test_md, re.M)
    if sections != [str(i) for i in range(1, len(sections) + 1)]:
        problems.append(f"02 §6 subsections are not numbered consecutively: {sections}")
    uncovered = sorted(frs - {r for c in cases for r in c["requirements"]})
    if uncovered:
        problems.append(f"requirements without test cases: {uncovered}")

    # Confirmed values (README) and design values.
    expect = {
        ("schemaVersion",): 2, ("enabled",): True, ("targetBrightness",): 0.15,
        ("restorePolicy",): "ON_TARGET_EXIT", ("bannerVisibleMs",): 3000,
        ("scheduledRestoreAfterMs",): None, ("ios", "notificationValidityMs"): 45000,
        ("ios", "validityUpperBoundInclusive"): True, ("android", "systemSettingsTargetRaw"): 38,
        ("android", "entryConfirmationTimeoutMs"): 10000, ("android", "foregroundObservationMaxAgeMs"): 2000,
        ("operationResultTimeoutMs",): 15000, ("diagnostics", "maxEvents"): 200, ("diagnostics", "maxAgeDays"): 7,
    }
    for keys, value in expect.items():
        node = config
        for k in keys:
            node = node.get(k, "<missing>") if isinstance(node, dict) else "<missing>"
        if node != value:
            problems.append(f"config {'.'.join(keys)} = {node!r}, expected {value!r}")
    if round(config["targetBrightness"] * 255) != config["android"]["systemSettingsTargetRaw"]:
        problems.append("Android target raw does not match round(target × 255)")
    targets = config.get("targets", [])
    if not targets or targets[0].get("id") != "com.instagram.android" or not targets[0].get("verifiedWording"):
        problems.append("default config must keep the Instagram verified-wording preset")

    # Scenarios reference real cases and every UNIT case has evidence on each of its platforms.
    scenarios = all_scenarios()
    coverage = defaultdict(set)
    for sid, count in Counter(s["id"] for s in scenarios).items():
        if count > 1:
            problems.append(f"duplicate scenario id {sid}")
    for s in scenarios:
        for cid in s.get("cases", [s["id"]]):
            if cid not in ids:
                problems.append(f"scenario {s['id']} references unknown case {cid}")
            if not s.get("domainOnly"):
                coverage[cid].add(s["platform"])
    by_id = {c["id"]: c for c in cases}
    for c in cases:
        if c["layer"] != "UNIT" or c["id"] in COMPONENT:
            continue
        need = {"IOS", "ANDROID"} if c["platform"] == "BOTH" else {c["platform"]}
        if need - coverage[c["id"]]:
            problems.append(f"{c['id']}: no scenario for {sorted(need - coverage[c['id']])}")
    for s in scenarios:
        for cid in s.get("cases", []):
            if cid in by_id and by_id[cid]["layer"] != "UNIT" and not s.get("domainOnly"):
                problems.append(f"scenario {s['id']} must be domainOnly for {by_id[cid]['layer']} case {cid}")
    return problems, catalog, scenarios


def all_scenarios():
    out = []
    for f in sorted(glob.glob(path("contracts", "scenarios", "*.json"))):
        with open(f, encoding="utf-8") as fh:
            out += json.load(fh)["scenarios"]
    return out


# ---------------------------------------------------------------- running suites

def run(cmd, cwd=ROOT):
    try:
        return subprocess.run(cmd, cwd=cwd, capture_output=True, text=True, check=False)
    except OSError as error:
        return subprocess.CompletedProcess(cmd, 127, stdout="", stderr=str(error))


def swift_results():
    """Suite and test level results from `swift test` (swift-testing output)."""
    out = run(["swift", "test"], cwd=path("ios", "ReelDimCore"))
    text = out.stdout + out.stderr
    results = {}
    for status, kind, name in re.findall(r"([✔✘]) (Suite|Test) (\S+?)(?:\(.*?\))? (?:passed|failed)", text):
        results[name] = status == "✔"
    for status, suite in re.findall(r"([✔✘]) Suite (\w+)", text):
        results[suite] = results.get(suite, True) and status == "✔"
    for status, test in re.findall(r"([✔✘]) Test (\w+)\(", text):
        results[test] = status == "✔"
    ok = out.returncode == 0
    return ok, results, text


def scenario_lines(text):
    return {m[0]: m[1] == "PASS" for m in re.findall(r"^SCENARIO (\S+) (PASS|FAIL)", text, re.M)}


def junit_status(tc):
    if tc.find("failure") is not None or tc.find("error") is not None:
        return False
    if tc.find("skipped") is not None:
        return None
    return True


def junit_results(pattern):
    results = {}
    for f in glob.glob(pattern, recursive=True):
        root = ET.parse(f).getroot()
        for tc in root.iter("testcase"):
            passed = junit_status(tc)
            cls = tc.get("classname", "").split(".")[-1]
            for key in (tc.get("name"), cls, f"{cls}.{tc.get('name')}"):
                previous = results.get(key, True)
                results[key] = False if previous is False or passed is False else (
                    None if previous is None or passed is None else True)
    return results


def collect_evidence():
    ev = {"runner": {}}
    swift_ok, swift, _ = swift_results()
    ev["runner"]["swift"] = swift_ok
    ev["swift"] = swift
    swift_replay = run(["swift", "run", "-c", "release", "--package-path", path("ios", "ReelDimCore"),
                        "reeldim-replay", "scenarios", path("contracts", "scenarios")])
    ev["runner"]["swift_scenarios"] = swift_replay.returncode == 0
    ev["swift_scenarios"] = scenario_lines(swift_replay.stdout)

    # These files are generated evidence, not fixtures. A failed build must not reuse yesterday's PASS.
    junit_pattern = path("android", "core", "build", "test-results", "test", "*.xml")
    for f in glob.glob(junit_pattern) + glob.glob(path("android", "core", "build", "replay", "*.txt")):
        os.remove(f)
    gradle = run(["./gradlew", "--no-daemon", "-q", ":core:test", "--rerun-tasks"], cwd=path("android"))
    ev["runner"]["kotlin"] = gradle.returncode == 0
    ev["kotlin"] = junit_results(junit_pattern)
    ev["kotlin_scenarios"] = {}
    scenario_file = path("android", "core", "build", "replay", "scenarios.txt")
    if os.path.isfile(scenario_file):
        with open(scenario_file, encoding="utf-8") as f:
            ev["kotlin_scenarios"] = scenario_lines(f.read())

    replay = run([sys.executable, path("tools", "compare_replay.py"), "--no-run"])
    ev["replay_match"] = replay.returncode == 0 and "CROSS_PLATFORM_REPLAY MATCH" in replay.stdout
    ev["replay_summary"] = (replay.stdout + replay.stderr).strip().splitlines()

    tests = run([sys.executable, "-m", "unittest", "-q", "tools.test_spec_check", "tools.test_compare_replay", "tools.test_generate_shortcuts"])
    ev["python"] = {"spec_check_tests": tests.returncode == 0}
    ev["runner"]["python"] = tests.returncode == 0

    ev["android"] = junit_results(path("android", "app", "build", "outputs", "androidTest-results", "**", "*.xml"))
    ev["device_runs"] = device_runs()
    ev["android_device"] = sorted({os.path.basename(f) for f in glob.glob(
        path("android", "app", "build", "outputs", "androidTest-results", "**", "*.xml"), recursive=True)})
    return ev


def device_runs():
    """On-device results: latest iOS xcresult and Android instrumentation XML. Device names are not recorded."""
    runs = []
    results = sorted(glob.glob(path("ios", "App", "build-device", "Logs", "Test", "*.xcresult"))
                     + glob.glob(path("reports", "device-*", "*.xcresult")), key=os.path.getmtime)
    if results:
        out = run(["xcrun", "xcresulttool", "get", "test-results", "tests", "--path", results[-1]])
        if out.returncode == 0:
            data = json.loads(out.stdout)
            cases = []

            def walk(node):
                if node.get("nodeType") == "Test Case":
                    cases.append((node["name"].rstrip("()"), {"Passed": True, "Failed": False}.get(node["result"])))
                for child in node.get("children", []):
                    walk(child)
            for node in data.get("testNodes", []):
                walk(node)
            for d in data.get("devices", []):
                runs.append({"platform": "iOS", "device": f"{d['modelName']}, iOS {d['osVersion']} ({d['osBuildNumber']})",
                             "physical": True, "tests": cases, "source": os.path.relpath(results[-1], ROOT)})
    for f in glob.glob(path("android", "app", "build", "outputs", "androidTest-results", "connected", "**", "*.xml"), recursive=True):
        root = ET.parse(f).getroot()
        props = {p.get("name"): p.get("value") for p in root.iter("property")}
        cases = [(tc.get("name"), junit_status(tc)) for tc in root.iter("testcase")]
        emulator = "(AVD)" in os.path.basename(f)
        runs.append({"platform": "Android", "device": f"{props.get('device', 'unknown')}, Android API {props.get('os.version', props.get('api', '?'))}"
                     if not emulator else "에뮬레이터 " + props.get("device", ""),
                     "physical": not emulator, "tests": cases, "source": os.path.basename(f)})
    return runs


def current_result(ev, runner, result):
    if result is True and not ev.get("runner", {}).get(runner, False):
        return None
    return result


def lookup(ev, runner, name):
    if runner == "replay":
        return ev.get("replay_match", False)
    table = ev.get(runner, {})
    result = table.get(name)
    if runner == "swift" and "." in name:
        suite, test = name.split(".", 1)
        result = table.get(test) if table.get(suite) is True else None
    return current_result(ev, runner, result) if runner in ("swift", "kotlin", "python") else result


def decide(case, scenarios, ev):
    """Returns (executionStatus, actualResult, partialEvidence)."""
    cid = case["id"]
    related = [s for s in scenarios if cid in s.get("cases", [s["id"]])]
    full = [s for s in related if not s.get("domainOnly")]
    domain = [s for s in related if s.get("domainOnly")]
    if case["layer"] != "UNIT":
        partial = []
        for s in domain:
            sw = current_result(ev, "swift_scenarios", ev["swift_scenarios"].get(s["id"]))
            kt = current_result(ev, "kotlin", ev["kotlin_scenarios"].get(s["id"]))
            partial.append({"kind": "DOMAIN_REPLAY", "scenario": s["id"], "swift": sw, "kotlin": kt})
        for runner, name in PARTIAL.get(cid, []):
            result = lookup(ev, runner, name)
            if result is not None:
                partial.append({"kind": "EMULATOR_ADAPTER_TEST" if runner == "android" else "ENGINE_SQLITE_TEST",
                                "test": name, "passed": result})
        return "NOT_RUN", None, partial
    checks = []
    for s in full:
        checks.append((f"scenario {s['id']} (Swift)", current_result(ev, "swift_scenarios", ev["swift_scenarios"].get(s["id"]))))
        checks.append((f"scenario {s['id']} (Kotlin)", current_result(ev, "kotlin", ev["kotlin_scenarios"].get(s["id"]))))
    for runner, name in COMPONENT.get(cid, []) + ENGINE_REGRESSIONS.get(cid, []):
        checks.append((f"{runner}:{name}", lookup(ev, runner, name)))
    if any(r is False for _, r in checks):
        status = "FAIL"
    elif not checks or any(r is None for _, r in checks):
        return "NOT_RUN", None, []
    else:
        status = "PASS"
    return status, {
        "runDate": TODAY,
        "evidence": [label for label, _ in checks],
        "failed": [label for label, r in checks if r is False],
        "missing": [label for label, r in checks if r is None],
        "crossPlatformReplay": "MATCH" if ev.get("replay_match") else "MISMATCH",
    }, []


# ---------------------------------------------------------------- report

def summarize(cases):
    by_status = Counter(c["executionStatus"] for c in cases)
    req = [c for c in cases if c["classification"] == "REQUIREMENT"]
    lim = [c for c in cases if c["classification"] == "KNOWN_LIMITATION"]
    return {
        "byStatus": dict(by_status),
        "requirementCases": len(req),
        "requirementPass": sum(c["executionStatus"] == "PASS" for c in req),
        "knownLimitationCases": len(lim),
        # A reproduced limitation is not a pass of the user's intent (02 §5).
        "knownLimitationCountedAsPass": 0,
        "byLayer": {layer: dict(Counter(c["executionStatus"] for c in cases if c["layer"] == layer))
                    for layer in ("UNIT", "INTEGRATION", "DEVICE")},
    }


def write_report(catalog, ev, problems):
    cases = catalog["cases"]
    s = summarize(cases)
    lines = [
        "# ReelDim 검증 보고서",
        "",
        f"생성일: {TODAY} · 생성 도구: `python3 tools/spec_check.py --run`",
        "",
        "## 1. 문서 구조 검사",
        "",
        "통과" if not problems else "실패",
        "",
        *[f"- {p}" for p in problems],
        "",
        "구조 검사는 문서와 카탈로그의 일관성만 본다. 기능 결과가 아니다.",
        "",
        "## 2. 자동 실행 결과",
        "",
        "| 실행기 | 결과 |",
        "|---|---|",
        f"| Swift `swift test` (ReelDimCore, ReelDimEngine) | {'통과' if ev['runner']['swift'] else '실패'} |",
        f"| Kotlin `:core:test` | {'통과' if ev['runner']['kotlin'] else '실패'} |",
        f"| 교차 플랫폼 재생 비교 | {'일치' if ev['replay_match'] else '불일치'} |",
        f"| 보고서 도구 단위 테스트 | {'통과' if ev['python']['spec_check_tests'] else '실패'} |",
        f"| Android 계측 테스트(기존 결과 파일, 이번 명령에서 재실행 안 함) | "
        f"{'없음' if not ev['android'] else ('실패' if any(v is False for v in ev['android'].values()) else '미실행 포함' if any(v is None for v in ev['android'].values()) else '통과')} |",
        "",
        "```text",
        *ev["replay_summary"],
        "```",
        "",
        "## 3. 테스트 카탈로그 상태",
        "",
        "| 계층 | PASS | FAIL | NOT_RUN |",
        "|---|---:|---:|---:|",
        *[f"| {layer} | {v.get('PASS', 0)} | {v.get('FAIL', 0)} | {v.get('NOT_RUN', 0)} |" for layer, v in s["byLayer"].items()],
        "",
        f"요구사항 케이스 {s['requirementCases']}건 중 PASS {s['requirementPass']}건. "
        f"구조적 한계(KNOWN_LIMITATION) {s['knownLimitationCases']}건은 실행 여부와 무관하게 요구사항 통과로 세지 않는다.",
        "",
        "INTEGRATION·DEVICE 케이스는 실제 Instagram, 단축어 자동화, 실기기가 필요하므로 NOT_RUN으로 둔다. "
        "아래 부분 증거는 도메인 로직 재생이나 에뮬레이터 어댑터 시험이며 해당 케이스의 통과를 뜻하지 않는다.",
        "",
        "| 케이스 | 계층 | 부분 증거 |",
        "|---|---|---|",
    ]
    for c in cases:
        if c.get("partialEvidence"):
            items = []
            for p in c["partialEvidence"]:
                if p["kind"] == "DOMAIN_REPLAY":
                    values = (p["swift"], p["kotlin"])
                    verdict = "실패" if False in values else "미실행" if None in values else "통과"
                    items.append(f"도메인 재생 `{p['scenario']}` {verdict}")
                else:
                    label = "에뮬레이터" if p["kind"] == "EMULATOR_ADAPTER_TEST" else "SQLite 엔진"
                    items.append(f"{label} `{p['test']}` {'통과' if p['passed'] else '실패'}")
            lines.append(f"| {c['id']} | {c['layer']} | {'<br>'.join(items)} |")
    lines += ["", "## 4. 실기기·에뮬레이터 실행", "",
              "실기기 결과는 OS 어댑터와 저장소를 실제 환경에서 확인한 것이다. Instagram 알림과 단축어 자동화가 빠져 있으므로 "
              "INTEGRATION·DEVICE 케이스를 PASS로 바꾸지 않는다.", ""]
    for r in ev.get("device_runs", []):
        passed = sum(ok is True for _, ok in r["tests"])
        lines.append(f"- {r['platform']} {'실기기' if r['physical'] else ''} {r['device']}: {passed}/{len(r['tests'])} 통과")
        lines.append(f"  - 기존 결과 파일: `{r['source']}` (이번 명령에서 기기 시험을 재실행하지 않음)")
        lines += [f"  - {'미실행' if ok is None else '통과' if ok else '실패'} `{name}`" for name, ok in r["tests"]]
    if not ev.get("device_runs"):
        lines.append("- 실행 기록 없음")
    lines += ["", "## 5. 실패 케이스", ""]
    failed = [c for c in cases if c["executionStatus"] == "FAIL"]
    lines += [f"- {c['id']}: {', '.join(c['actualResult']['failed'])}" for c in failed] or ["없음"]
    lines.append("")
    os.makedirs(path("reports"), exist_ok=True)
    with open(path("reports", "verification_report.md"), "w", encoding="utf-8") as f:
        f.write("\n".join(lines))
    return s


def sync_markdown(catalog):
    """Writes each case's execution status into 02 so the two never disagree."""
    with open(path("02_state_machine_test_spec.md"), encoding="utf-8") as f:
        md = f.read()
    for c in catalog["cases"]:
        md = re.sub(rf"(#### {c['id']} · [^\n]*\n\n`[^\n]*?` · )\*\*\w+\*\*", rf"\g<1>**{c['executionStatus']}**", md)
    with open(path("02_state_machine_test_spec.md"), "w", encoding="utf-8") as f:
        f.write(md)


def write_structure_validation(catalog, problems, summary=None):
    cases = catalog["cases"]
    out = {
        "documentDate": TODAY,
        "validationScope": "DOCUMENT_AND_JSON_STRUCTURE",
        "structureValidation": "PASS" if not problems else "FAIL",
        "problems": problems,
        "testCases": len(cases),
        "requirementsCoveredByDesignedCases": len({r for c in cases for r in c["requirements"]}),
        "caseCountByGroup": dict(sorted(Counter(c["id"].split("-")[1] for c in cases).items())),
        "caseCountByLayer": dict(Counter(c["layer"] for c in cases)),
        "knownLimitationCases": sum(c["classification"] == "KNOWN_LIMITATION" for c in cases),
        "sharedScenarios": len(all_scenarios()),
        "functionalResults": "SEE_04_AND_REPORT" if summary else "NOT_COLLECTED",
        "note": "구조 검사 결과다. 기능 결과는 04_test_case_catalog.json의 executionStatus와 reports/verification_report.md에 따로 있다.",
    }
    with open(path("05_structure_validation.json"), "w", encoding="utf-8") as f:
        f.write(json.dumps(out, ensure_ascii=False, indent=2) + "\n")


def verification_passed(cases, ev, problems):
    units = [c for c in cases if c["layer"] == "UNIT"]
    return (not problems and bool(units) and all(c["executionStatus"] == "PASS" for c in units)
            and all(ev.get("runner", {}).get(r, False) for r in ("swift", "kotlin", "swift_scenarios", "python"))
            and ev.get("replay_match", False) and ev.get("python", {}).get("spec_check_tests", False))


def main():
    problems, catalog, scenarios = structure_checks()
    if "--run" not in sys.argv:
        write_structure_validation(catalog, problems)
        print("STRUCTURE", "PASS" if not problems else "FAIL")
        for p in problems:
            print(" -", p)
        sys.exit(0 if not problems else 1)
    ev = collect_evidence()
    for c in catalog["cases"]:
        status, actual, partial = decide(c, scenarios, ev)
        c["executionStatus"] = status
        c["actualResult"] = actual
        if partial:
            c["partialEvidence"] = partial
        else:
            c.pop("partialEvidence", None)
    s = summarize(catalog["cases"])
    catalog["executionStatus"] = "PARTIAL: UNIT EXECUTED, INTEGRATION/DEVICE NOT_RUN"
    catalog["executionSummary"] = s
    catalog["documentDate"] = TODAY
    with open(path("04_test_case_catalog.json"), "w", encoding="utf-8") as f:
        f.write(json.dumps(catalog, ensure_ascii=False, indent=1) + "\n")
    sync_markdown(catalog)
    write_report(catalog, ev, problems)
    write_structure_validation(catalog, problems, s)
    print(json.dumps(s, ensure_ascii=False))
    ok = verification_passed(catalog["cases"], ev, problems)
    sys.exit(0 if ok else 1)


if __name__ == "__main__":
    main()
