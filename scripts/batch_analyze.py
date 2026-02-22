#!/usr/bin/env python3
"""
Batch Analyze — 从 iMessage 提取所有 xhslink 并批量入库
用法: python3 batch_analyze.py [--db path] [--hours 24]
"""

import argparse
import json
import os
import re
import sqlite3
import subprocess
import sys


def find_xhslinks(hours: int = 24) -> list[str]:
    """Extract xhslink.com URLs from Messages.db."""
    db_path = os.path.expanduser("~/Library/Messages/chat.db")
    try:
        conn = sqlite3.connect(f"file:{db_path}?mode=ro", uri=True)
        cur = conn.cursor()
        cur.execute(f"""
            SELECT text
            FROM message
            WHERE text LIKE '%xhslink.com%'
              AND date/1000000000 + 978307200 > strftime('%s', 'now', '-{hours * 3600}')
            ORDER BY date DESC
        """)
        links = set()
        for (text,) in cur.fetchall():
            if not text:
                continue
            urls = re.findall(r'https?://xhslink\.com/\S+', text)
            for u in urls:
                links.add(u.rstrip('.,!?;:）)'))
        conn.close()
        return sorted(links)
    except Exception as e:
        print(f"Error reading Messages.db: {e}")
        print("Ensure Full Disk Access is granted to your terminal.")
        return []


def main():
    parser = argparse.ArgumentParser(description='Batch ingest xhslinks from iMessage')
    parser.add_argument('--db', default=os.path.expanduser(
        '~/.openclaw/workspace-Rednote/workspace.duckdb'))
    parser.add_argument('--hours', type=int, default=168, help='Look back N hours (default 168 = 7 days)')
    args = parser.parse_args()

    links = find_xhslinks(args.hours)
    print(f"Found {len(links)} xhslink URLs from last {args.hours}h")

    for i, url in enumerate(links, 1):
        print(f"\n[{i}/{len(links)}] {url}")
        subprocess.run([
            sys.executable, os.path.join(os.path.dirname(__file__), 'ingest.py'),
            url, '--db', args.db, '--source', 'iMessage自动抓取'
        ])

    print(f"\nDone. {len(links)} links processed.")


if __name__ == '__main__':
    main()
