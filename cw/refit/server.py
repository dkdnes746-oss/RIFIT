"""Serve the RIFIT pilot and store leads and funnel counts privately."""

import argparse
import csv
import json
import os
import re
import sqlite3
import sys
import time
from contextlib import contextmanager
from http import HTTPStatus
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import urlsplit

import workflow

PUBLIC = Path(__file__).resolve().parent / "public"
CATALOG = json.loads((PUBLIC / "catalog.json").read_text(encoding="utf-8"))
DATABASE = Path(os.environ.get("RIFIT_DB", PUBLIC.parent / ".runtime" / "rifit.sqlite3"))
SESSION = re.compile(r"[0-9a-f]{32}")
EMAIL = re.compile(r"[^\s@]+@(?:[^\s@.]+\.)+[^\s@.]+")
FLOWS = ("bids", "companies")
ROLES = ("supplier", "buyer")
SOURCES = ("header", "bids-list", "bids-detail", "companies-list", "companies-detail")
EVENTS = ("home_cta", "catalog_entry", "detail_view")
ASSETS = {
    "/pilot.js": ("pilot.js", "text/javascript; charset=utf-8"),
    "/app.js": ("app.js", "text/javascript; charset=utf-8"),
    "/styles.css": ("styles.css", "text/css; charset=utf-8"),
    "/catalog.json": ("catalog.json", "application/json; charset=utf-8"),
    "/mark.svg": ("mark.svg", "image/svg+xml"),
}
ROUTES = {
    "/", "/bids", "/companies", "/apply", "/privacy",
    "/resources", "/community", "/my", "/proposals", "/premium",
    "/welcome", "/login", "/terms", "/recover", "/settings", "/billing", "/notices",
}
PAGES = ROUTES | {
    f"/{flow}/{item['id']}"
    for flow in FLOWS
    for item in CATALOG[flow]
}
RETENTION_DAYS = 90
SCHEMA = """
CREATE TABLE IF NOT EXISTS leads (
    email TEXT NOT NULL,
    interest TEXT NOT NULL,
    role TEXT NOT NULL,
    category TEXT NOT NULL,
    region TEXT,
    source TEXT NOT NULL,
    created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (email, interest)
);
CREATE TABLE IF NOT EXISTS events (
    session TEXT NOT NULL,
    name TEXT NOT NULL,
    flow TEXT NOT NULL,
    PRIMARY KEY (session, name, flow)
);
CREATE TABLE IF NOT EXISTS signup_counts (
    source TEXT NOT NULL,
    interest TEXT NOT NULL,
    total INTEGER NOT NULL,
    PRIMARY KEY (source, interest)
);
"""


class InvalidInput(Exception):
    pass


@contextmanager
def connect():
    database = sqlite3.connect(DATABASE)
    try:
        with database:
            yield database
    finally:
        database.close()


def remove_expired_leads(database):
    database.execute(
        "DELETE FROM leads WHERE created_at <= datetime('now', ?)",
        (f"-{RETENTION_DAYS} days",),
    )


def initialize():
    DATABASE.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
    with connect() as database:
        database.executescript(SCHEMA + workflow.SCHEMA)
        remove_expired_leads(database)


def option(data, key, options, message):
    value = data.get(key)
    if value not in options:
        raise InvalidInput(message)
    return value


def session_id(data):
    value = data.get("session")
    if not isinstance(value, str) or not SESSION.fullmatch(value):
        raise InvalidInput("페이지를 새로고침한 뒤 다시 시도해 주세요.")
    return value


def track(data):
    session = session_id(data)
    event = option(data, "event", ("home_view", *EVENTS), "지원하지 않는 이벤트입니다.")
    flows = ("home",) if event == "home_view" else FLOWS
    flow = option(data, "flow", flows, "지원하지 않는 탐색 경로입니다.")
    with connect() as database:
        database.execute("INSERT OR IGNORE INTO events VALUES (?, ?, ?)", (session, event, flow))
    return {"ok": True}


def signup(data):
    session = session_id(data)
    email = data.get("email")
    if not isinstance(email, str) or len(email.strip()) > 254 or not EMAIL.fullmatch(email.strip()):
        raise InvalidInput("올바른 이메일 주소를 입력해 주세요.")
    role = option(data, "role", ROLES, "신청자 역할을 선택해 주세요.")
    interest = option(data, "interest", FLOWS, "관심 기능을 선택해 주세요.")
    category = option(data, "category", CATALOG["categories"], "관심 분야를 선택해 주세요.")
    region = option(data, "region", ["", *CATALOG["regions"]], "올바른 관심 지역을 선택해 주세요.")
    source = option(data, "source", SOURCES, "신청 페이지를 다시 열어 주세요.")
    if data.get("consent") is not True:
        raise InvalidInput("신청하려면 개인정보 수집에 동의해 주세요.")

    with connect() as database:
        remove_expired_leads(database)
        result = database.execute(
            """
            INSERT INTO leads (email, interest, role, category, region, source)
            VALUES (?, ?, ?, ?, ?, ?)
            ON CONFLICT (email, interest) DO NOTHING
            """,
            (email.strip().casefold(), interest, role, category, region or None, source),
        )
        if result.rowcount:
            database.execute(
                """
                INSERT INTO signup_counts (source, interest, total) VALUES (?, ?, 1)
                ON CONFLICT (source, interest) DO UPDATE SET total = total + 1
                """,
                (source, interest),
            )
            if source.endswith("-detail"):
                flow = source.split("-", 1)[0]
                database.execute(
                    "INSERT OR IGNORE INTO events VALUES (?, 'detail_signup', ?)",
                    (session, flow),
                )
    return {"ok": True}


def metrics():
    def ratio(numerator, denominator):
        return round(100 * numerator / denominator, 1) if denominator else None

    def action_count(database, event, flow):
        return database.execute(
            "SELECT COUNT(*) FROM events WHERE name = ? AND flow = ?", (event, flow)
        ).fetchone()[0]

    def funnel_count(database, event, flow, next_event, next_flow):
        return database.execute(
            """
            SELECT COUNT(*) FROM events AS first JOIN events AS next USING (session)
            WHERE first.name = ? AND first.flow = ? AND next.name = ? AND next.flow = ?
            """,
            (event, flow, next_event, next_flow),
        ).fetchone()[0]

    with connect() as database:
        home_visits = action_count(database, "home_view", "home")
        funnels = {}
        for flow in FLOWS:
            cta = funnel_count(database, "home_view", "home", "home_cta", flow)
            catalog = action_count(database, "catalog_entry", flow)
            catalog_detail = funnel_count(database, "catalog_entry", flow, "detail_view", flow)
            detail = action_count(database, "detail_view", flow)
            completed = funnel_count(database, "detail_view", flow, "detail_signup", flow)
            funnels[flow] = {
                "home_cta_sessions": cta,
                "home_cta_rate_pct": ratio(cta, home_visits),
                "catalog_sessions": catalog,
                "catalog_to_detail_sessions": catalog_detail,
                "catalog_to_detail_rate_pct": ratio(catalog_detail, catalog),
                "detail_sessions": detail,
                "detail_to_signup_sessions": completed,
                "detail_to_signup_rate_pct": ratio(completed, detail),
            }
        signups = [
            {"source": source, "interest": interest, "total": total}
            for source, interest, total in database.execute(
                "SELECT source, interest, total FROM signup_counts ORDER BY source, interest"
            )
        ]
    return {"home_sessions": home_visits, "funnels": funnels, "signups_by_source": signups}


class Handler(BaseHTTPRequestHandler):
    def reply(self, status, body, content_type, send_body=True):
        self.send_response(status)
        self.send_header("Content-Type", content_type)
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-store")
        self.send_header("X-Content-Type-Options", "nosniff")
        self.send_header("Referrer-Policy", "same-origin")
        self.send_header("Content-Security-Policy", "default-src 'self'; base-uri 'none'; form-action 'self'")
        self.end_headers()
        if send_body:
            self.wfile.write(body)

    def json_reply(self, status, data):
        self.reply(status, json.dumps(data, ensure_ascii=False).encode("utf-8"), "application/json; charset=utf-8")

    def page(self, send_body):
        path = urlsplit(self.path).path.rstrip("/") or "/"
        workflow_assets = {
            "/work": ("workflow.html", "text/html; charset=utf-8"),
            "/workflow.js": ("workflow.js", "text/javascript; charset=utf-8"),
            "/workflow.css": ("workflow.css", "text/css; charset=utf-8"),
        }
        if path in workflow_assets:
            filename, content_type = workflow_assets[path]
            self.reply(HTTPStatus.OK, (PUBLIC / filename).read_bytes(), content_type, send_body)
            return
        if path in ASSETS:
            filename, content_type = ASSETS[path]
            asset = PUBLIC / filename
            if asset.is_file():
                self.reply(HTTPStatus.OK, asset.read_bytes(), content_type, send_body)
                return
        if path in PAGES or path.startswith(("/bids/", "/companies/")):
            status = HTTPStatus.OK if path in PAGES else HTTPStatus.NOT_FOUND
            self.reply(status, (PUBLIC / "index.html").read_bytes(), "text/html; charset=utf-8", send_body)
            return
        self.reply(HTTPStatus.NOT_FOUND, b"Not found", "text/plain; charset=utf-8", send_body)

    def do_GET(self):
        self.page(True)

    def do_HEAD(self):
        self.page(False)

    def do_POST(self):
        path = urlsplit(self.path).path
        if path.startswith("/api/work/"):
            self.workflow(path.removeprefix("/api/work/"))
            return
        action = {"/api/events": track, "/api/signups": signup}.get(path)
        if action is None:
            self.json_reply(HTTPStatus.NOT_FOUND, {"error": "요청한 경로가 없습니다."})
            return
        if self.headers.get("Sec-Fetch-Site") == "cross-site":
            self.json_reply(HTTPStatus.FORBIDDEN, {"error": "이 페이지에서 다시 시도해 주세요."})
            return
        if self.headers.get_content_type() != "application/json":
            self.json_reply(HTTPStatus.UNSUPPORTED_MEDIA_TYPE, {"error": "지원하지 않는 요청입니다."})
            return
        try:
            size = int(self.headers.get("Content-Length", "0"))
            if not 0 < size <= 4096:
                raise InvalidInput("입력값을 확인해 주세요.")
            data = json.loads(self.rfile.read(size))
            if not isinstance(data, dict):
                raise InvalidInput("입력값을 확인해 주세요.")
            response = action(data)
        except (UnicodeError, ValueError, RecursionError):
            self.json_reply(HTTPStatus.BAD_REQUEST, {"error": "입력값을 확인해 주세요."})
        except InvalidInput as error:
            self.json_reply(HTTPStatus.BAD_REQUEST, {"error": str(error)})
        except sqlite3.Error:
            self.log_error("Could not complete database operation for %s", path)
            self.json_reply(HTTPStatus.SERVICE_UNAVAILABLE, {"error": "잠시 후 다시 시도해 주세요."})
        else:
            self.json_reply(HTTPStatus.OK, response)

    def workflow(self, action):
        if self.headers.get("Sec-Fetch-Site") == "cross-site" or self.headers.get_content_type() != "application/json":
            self.json_reply(403, {"error": "이 페이지에서 다시 시도해 주세요."})
            return
        try:
            size = int(self.headers.get("Content-Length", "0"))
            if not 0 < size <= workflow.MAX_BODY:
                raise workflow.WorkflowError("요청 크기를 확인해 주세요.", 413)
            data = json.loads(self.rfile.read(size))
            if not isinstance(data, dict):
                raise ValueError("Expected an object")
            key = self.headers.get("Authorization", "").removeprefix("Bearer ")
            with connect() as database:
                if action not in {"view", "reports", "download", "brief-download", "evaluate", "bid-assist", "admin-list"}:
                    database.execute("BEGIN IMMEDIATE")
                result = workflow.handle(database, action, data, key)
            self.json_reply(200, result)
        except workflow.WorkflowError as error:
            self.json_reply(error.status, {"error": str(error)})
        except (ValueError, RecursionError):
            self.json_reply(400, {"error": "요청 내용을 확인해 주세요."})
        except sqlite3.Error:
            self.log_error("Could not complete workflow operation")
            self.json_reply(503, {"error": "잠시 후 다시 시도해 주세요."})

    def log_request(self, code="-", size="-"):
        self.log_message("%s %s %s", self.command, urlsplit(self.path).path, code)


class PilotServer(ThreadingHTTPServer):
    next_cleanup = time.monotonic() + 3600

    def service_actions(self):
        if time.monotonic() < self.next_cleanup:
            return
        self.next_cleanup = time.monotonic() + 3600
        try:
            with connect() as database:
                remove_expired_leads(database)
        except sqlite3.Error:
            print("Could not remove expired leads", file=sys.stderr)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--port", type=int, default=3000)
    parser.add_argument("--host", default="127.0.0.1")
    output = parser.add_mutually_exclusive_group()
    output.add_argument("--metrics", action="store_true", help="Print anonymous funnel counts as JSON.")
    output.add_argument("--export-leads", action="store_true", help="Print contact information as CSV to a private destination.")
    args = parser.parse_args()
    os.umask(0o077)
    initialize()
    if args.metrics:
        print(json.dumps(metrics(), ensure_ascii=False, indent=2))
    elif args.export_leads:
        with connect() as database:
            records = database.execute(
                "SELECT email, interest, role, category, region, source, created_at FROM leads ORDER BY created_at"
            )
            writer = csv.writer(sys.stdout)
            writer.writerow([column[0] for column in records.description])
            for record in records:
                writer.writerow([
                    "'" + value if isinstance(value, str) and value.startswith(("=", "+", "-", "@")) else value
                    for value in record
                ])
    else:
        with PilotServer((args.host, args.port), Handler) as server:
            print(f"RIFIT listening on {args.host}:{server.server_port}", flush=True)
            try:
                server.serve_forever()
            except KeyboardInterrupt:
                pass


if __name__ == "__main__":
    main()
