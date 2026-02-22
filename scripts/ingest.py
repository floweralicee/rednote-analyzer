#!/usr/bin/env python3
"""
Rednote Ingest — 解析小红书链接，提取元数据，写入 DuckDB
用法: python3 ingest.py <xhslink_url> [--db path/to/workspace.duckdb]
"""

import argparse
import json
import re
import subprocess
import sys
import os
from urllib.request import urlopen, Request
from urllib.parse import urlparse


def resolve_xhslink(short_url: str) -> str:
    """Resolve xhslink.com short URL to full xiaohongshu.com URL."""
    try:
        req = Request(short_url, method='HEAD', headers={'User-Agent': 'Mozilla/5.0'})
        req.get_method = lambda: 'GET'
        resp = urlopen(req, timeout=10)
        return resp.url
    except Exception:
        return short_url


def extract_note_id(url: str) -> str | None:
    """Extract note ID from xiaohongshu URL."""
    m = re.search(r'/(?:explore|discovery/item)/([a-f0-9]+)', url)
    return m.group(1) if m else None


def duckdb_exec(db_path: str, sql: str) -> str:
    """Execute SQL against DuckDB and return output."""
    result = subprocess.run(
        ['duckdb', db_path, '-json', sql],
        capture_output=True, text=True, timeout=30
    )
    return result.stdout.strip()


def insert_entry(db_path: str, title: str, url: str, source: str = 'iMessage自动抓取'):
    """Insert a new rednote_content entry."""
    # Check if URL already exists
    check = duckdb_exec(db_path, f"""
        SELECT entry_id FROM v_rednote_content WHERE "URL" = '{url}' LIMIT 1
    """)
    if check and check != '[]':
        print(f"Already exists: {url}")
        return None

    sql = f"""
    BEGIN TRANSACTION;
    INSERT INTO entries (object_id)
    VALUES ((SELECT id FROM objects WHERE name = 'rednote_content'))
    RETURNING id;
    """
    result = duckdb_exec(db_path, sql)
    
    try:
        entry_id = json.loads(result)[0]['id']
    except (json.JSONDecodeError, IndexError, KeyError):
        print(f"Failed to create entry: {result}")
        return None

    fields = {
        'Title': title or 'Untitled',
        'URL': url,
        'Source': source,
        'Status': '待分析',
    }

    for field_name, value in fields.items():
        escaped = value.replace("'", "''")
        duckdb_exec(db_path, f"""
            INSERT INTO entry_fields (entry_id, field_id, value)
            VALUES (
                '{entry_id}',
                (SELECT id FROM fields
                 WHERE object_id = (SELECT id FROM objects WHERE name = 'rednote_content')
                 AND name = '{field_name}'),
                '{escaped}'
            ) ON CONFLICT (entry_id, field_id) DO UPDATE SET value = excluded.value, updated_at = now();
        """)

    print(f"Ingested: {title} → {entry_id}")
    return entry_id


def main():
    parser = argparse.ArgumentParser(description='Ingest 小红书 link into DuckDB')
    parser.add_argument('url', help='xhslink.com or xiaohongshu.com URL')
    parser.add_argument('--db', default=os.path.expanduser(
        '~/.openclaw/workspace-Rednote/workspace.duckdb'))
    parser.add_argument('--source', default='iMessage自动抓取')
    parser.add_argument('--title', default=None)
    args = parser.parse_args()

    url = args.url.strip()
    if 'xhslink.com' in url:
        print(f"Resolving short URL: {url}")
        url = resolve_xhslink(url)
        print(f"Resolved to: {url}")

    title = args.title or f"小红书笔记 {extract_note_id(url) or url[-12:]}"
    insert_entry(args.db, title, url, args.source)


if __name__ == '__main__':
    main()
