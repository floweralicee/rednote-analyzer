#!/bin/bash
# iMessage → 小红书链接自动抓取脚本
# 监控 Alice 给自己发的 iMessage，提取 xhslink.com 链接
# 用法: 由 cron job 定期执行，或手动运行

WORKSPACE="/Users/alicechen/.openclaw/workspace-Rednote"
DB="$WORKSPACE/workspace.duckdb"
STATE_FILE="$WORKSPACE/scripts/.imsg_last_check"
LINKS_FILE="$WORKSPACE/scripts/.pending_links"

mkdir -p "$WORKSPACE/scripts"

# Get last check timestamp (or default to 1 hour ago)
if [ -f "$STATE_FILE" ]; then
  LAST_CHECK=$(cat "$STATE_FILE")
else
  LAST_CHECK=$(date -v-1H +%s)
fi

# Query Messages.db directly for xhslink URLs from self-chat
# (imsg CLI needs Full Disk Access)
sqlite3 ~/Library/Messages/chat.db << 'SQLITE' 2>/dev/null | sort -u > "$LINKS_FILE.new"
SELECT DISTINCT
  CASE
    WHEN text LIKE '%xhslink.com/%' THEN
      substr(text,
        instr(text, 'http') ,
        instr(substr(text, instr(text, 'xhslink.com')), ' ') - instr(substr(text, instr(text, 'http')), ' ')
      )
    ELSE NULL
  END as url
FROM message
WHERE text LIKE '%xhslink.com%'
  AND date/1000000000 + 978307200 > strftime('%s', 'now', '-24 hours')
ORDER BY date DESC;
SQLITE

# Fallback: use regex extraction
python3 - << 'PYEOF'
import sqlite3, re, os, time

db_path = os.path.expanduser("~/Library/Messages/chat.db")
state_file = os.path.join(os.environ.get("WORKSPACE", "/Users/alicechen/.openclaw/workspace-Rednote"), "scripts/.imsg_last_check")
links_file = os.path.join(os.environ.get("WORKSPACE", "/Users/alicechen/.openclaw/workspace-Rednote"), "scripts/.pending_links")

try:
    conn = sqlite3.connect(f"file:{db_path}?mode=ro", uri=True)
    cur = conn.cursor()
    # Get messages from last 24h containing xhslink
    cur.execute("""
        SELECT text, datetime(date/1000000000 + 978307200, 'unixepoch', 'localtime') as ts
        FROM message
        WHERE text LIKE '%xhslink.com%'
          AND date/1000000000 + 978307200 > strftime('%s', 'now', '-86400')
        ORDER BY date DESC
    """)
    links = set()
    for row in cur.fetchall():
        text = row[0] or ""
        urls = re.findall(r'https?://xhslink\.com/\S+', text)
        for u in urls:
            # Clean trailing punctuation
            u = u.rstrip('.,!?;:）)')
            links.add(u)
    with open(links_file, 'w') as f:
        for link in sorted(links):
            f.write(link + '\n')
    print(f"Found {len(links)} xhslink URLs")
    conn.close()
except Exception as e:
    print(f"Error: {e}")
PYEOF

# Update last check
date +%s > "$STATE_FILE"

# Output found links
if [ -f "$LINKS_FILE" ]; then
  cat "$LINKS_FILE"
fi
