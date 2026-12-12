import os
import time
from contextlib import asynccontextmanager

import psycopg2
from fastapi import FastAPI
from fastapi.responses import HTMLResponse


def get_conn():
    return psycopg2.connect(
        host=os.environ["DB_HOST"],
        port=os.environ.get("DB_PORT", "5432"),
        dbname=os.environ["DB_NAME"],
        user=os.environ["DB_USER"],
        password=os.environ["DB_PASSWORD"],
    )


def init_db():
    """Create a demo table and seed it so the page has something to show."""
    for _ in range(10):  # retry while Postgres finishes starting
        try:
            conn = get_conn()
            break
        except psycopg2.OperationalError:
            time.sleep(2)
    else:
        raise RuntimeError("Could not connect to the database")

    with conn, conn.cursor() as cur:
        cur.execute(
            """
            CREATE TABLE IF NOT EXISTS items (
                id SERIAL PRIMARY KEY,
                name TEXT NOT NULL,
                created_at TIMESTAMP DEFAULT NOW()
            )
            """
        )
        cur.execute("SELECT COUNT(*) FROM items")
        if cur.fetchone()[0] == 0:
            cur.executemany(
                "INSERT INTO items (name) VALUES (%s)",
                [("First item",), ("Second item",), ("Third item",)],
            )
    conn.close()


@asynccontextmanager
async def lifespan(app: FastAPI):
    init_db()
    yield


app = FastAPI(lifespan=lifespan)


def fetch_items():
    conn = get_conn()
    try:
        with conn.cursor() as cur:
            cur.execute("SELECT id, name, created_at FROM items ORDER BY id")
            return cur.fetchall()
    finally:
        conn.close()


@app.get("/", response_class=HTMLResponse)
def index():
    rows = fetch_items()
    body = "".join(
        f"<tr><td>{r[0]}</td><td>{r[1]}</td><td>{r[2]:%Y-%m-%d %H:%M:%S}</td></tr>"
        for r in rows
    )
    return f"""
    <!DOCTYPE html>
    <html>
      <head>
        <title>FastAPI + PostgreSQL</title>
        <style>
          body {{ font-family: sans-serif; margin: 2rem; }}
          table {{ border-collapse: collapse; }}
          th, td {{ border: 1px solid #ccc; padding: 6px 12px; text-align: left; }}
          th {{ background: #f0f0f0; }}
        </style>
      </head>
      <body>
        <h1>Items from PostgreSQL</h1>
        <table>
          <tr><th>ID</th><th>Name</th><th>Created</th></tr>
          {body}
        </table>
      </body>
    </html>
    """


@app.get("/api/items")
def api_items():
    return [
        {"id": r[0], "name": r[1], "created_at": r[2].isoformat()}
        for r in fetch_items()
    ]