-- Rednote Analyzer — DuckDB Schema Init
-- Run: duckdb workspace.duckdb < schema/init.sql

CREATE OR REPLACE MACRO nanoid32() AS (
  SELECT string_agg(
    substr('0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz_-',
      (floor(random() * 64) + 1)::int, 1), '')
  FROM generate_series(1, 32)
);

CREATE TABLE IF NOT EXISTS objects (
  id VARCHAR PRIMARY KEY DEFAULT (nanoid32()),
  name VARCHAR NOT NULL UNIQUE,
  description VARCHAR,
  icon VARCHAR,
  default_view VARCHAR DEFAULT 'table',
  parent_document_id VARCHAR,
  sort_order INTEGER DEFAULT 0,
  source_app VARCHAR,
  immutable BOOLEAN DEFAULT false,
  created_at TIMESTAMPTZ DEFAULT now(),
  updated_at TIMESTAMPTZ DEFAULT now()
);

CREATE TABLE IF NOT EXISTS fields (
  id VARCHAR PRIMARY KEY DEFAULT (nanoid32()),
  object_id VARCHAR NOT NULL REFERENCES objects(id) ON DELETE CASCADE,
  name VARCHAR NOT NULL,
  description VARCHAR,
  type VARCHAR NOT NULL,
  required BOOLEAN DEFAULT false,
  default_value VARCHAR,
  related_object_id VARCHAR REFERENCES objects(id) ON DELETE SET NULL,
  relationship_type VARCHAR,
  enum_values JSON,
  enum_colors JSON,
  enum_multiple BOOLEAN DEFAULT false,
  sort_order INTEGER DEFAULT 0,
  created_at TIMESTAMPTZ DEFAULT now(),
  updated_at TIMESTAMPTZ DEFAULT now(),
  UNIQUE(object_id, name)
);

CREATE TABLE IF NOT EXISTS entries (
  id VARCHAR PRIMARY KEY DEFAULT (nanoid32()),
  object_id VARCHAR NOT NULL REFERENCES objects(id) ON DELETE CASCADE,
  sort_order INTEGER DEFAULT 0,
  created_at TIMESTAMPTZ DEFAULT now(),
  updated_at TIMESTAMPTZ DEFAULT now()
);

CREATE TABLE IF NOT EXISTS entry_fields (
  id VARCHAR PRIMARY KEY DEFAULT (nanoid32()),
  entry_id VARCHAR NOT NULL REFERENCES entries(id) ON DELETE CASCADE,
  field_id VARCHAR NOT NULL REFERENCES fields(id) ON DELETE CASCADE,
  value VARCHAR,
  created_at TIMESTAMPTZ DEFAULT now(),
  updated_at TIMESTAMPTZ DEFAULT now(),
  UNIQUE(entry_id, field_id)
);

CREATE TABLE IF NOT EXISTS documents (
  id VARCHAR PRIMARY KEY DEFAULT (nanoid32()),
  title VARCHAR DEFAULT 'Untitled',
  icon VARCHAR,
  cover_image VARCHAR,
  file_path VARCHAR NOT NULL UNIQUE,
  parent_id VARCHAR REFERENCES documents(id) ON DELETE CASCADE,
  parent_object_id VARCHAR REFERENCES objects(id) ON DELETE CASCADE,
  sort_order INTEGER DEFAULT 0,
  is_published BOOLEAN DEFAULT false,
  created_at TIMESTAMPTZ DEFAULT now(),
  updated_at TIMESTAMPTZ DEFAULT now()
);

-- rednote_content object
INSERT INTO objects (name, description, icon, default_view)
VALUES ('rednote_content', '小红书对标内容素材库 — 自动采集、分类、分析', 'bookmark', 'table')
ON CONFLICT (name) DO NOTHING;

-- Fields
INSERT INTO fields (object_id, name, type, required, sort_order) VALUES
  ((SELECT id FROM objects WHERE name = 'rednote_content'), 'Title', 'text', true, 0),
  ((SELECT id FROM objects WHERE name = 'rednote_content'), 'URL', 'text', true, 1),
  ((SELECT id FROM objects WHERE name = 'rednote_content'), 'Author', 'text', false, 2),
  ((SELECT id FROM objects WHERE name = 'rednote_content'), 'Transcript', 'richtext', false, 5),
  ((SELECT id FROM objects WHERE name = 'rednote_content'), 'Hook', 'text', false, 6),
  ((SELECT id FROM objects WHERE name = 'rednote_content'), 'Tags', 'text', false, 7),
  ((SELECT id FROM objects WHERE name = 'rednote_content'), 'Likes', 'number', false, 9),
  ((SELECT id FROM objects WHERE name = 'rednote_content'), 'Comments', 'number', false, 10),
  ((SELECT id FROM objects WHERE name = 'rednote_content'), 'Collects', 'number', false, 11),
  ((SELECT id FROM objects WHERE name = 'rednote_content'), 'AI Analysis', 'richtext', false, 13),
  ((SELECT id FROM objects WHERE name = 'rednote_content'), 'AI Draft', 'richtext', false, 14),
  ((SELECT id FROM objects WHERE name = 'rednote_content'), 'Notes', 'richtext', false, 15),
  ((SELECT id FROM objects WHERE name = 'rednote_content'), 'Publish Date', 'date', false, 12)
ON CONFLICT (object_id, name) DO NOTHING;

INSERT INTO fields (object_id, name, type, enum_values, enum_colors, sort_order) VALUES
  ((SELECT id FROM objects WHERE name = 'rednote_content'), 'Category', 'enum',
   '["AI+动画","Vibe Coding","AI工具","生活方式","职业建议","行业趋势","其他"]'::JSON,
   '["#ef4444","#8b5cf6","#3b82f6","#22c55e","#f59e0b","#ec4899","#94a3b8"]'::JSON, 3),
  ((SELECT id FROM objects WHERE name = 'rednote_content'), 'Source', 'enum',
   '["iMessage自动抓取","手动添加","浏览器采集"]'::JSON, NULL, 4),
  ((SELECT id FROM objects WHERE name = 'rednote_content'), 'Status', 'enum',
   '["待分析","已分析","已借鉴","已产出"]'::JSON,
   '["#94a3b8","#3b82f6","#f59e0b","#22c55e"]'::JSON, 8)
ON CONFLICT (object_id, name) DO NOTHING;

-- PIVOT view
CREATE OR REPLACE VIEW v_rednote_content AS
PIVOT (
  SELECT e.id as entry_id, e.created_at, e.updated_at,
         f.name as field_name, ef.value
  FROM entries e
  JOIN entry_fields ef ON ef.entry_id = e.id
  JOIN fields f ON f.id = ef.field_id
  WHERE e.object_id = (SELECT id FROM objects WHERE name = 'rednote_content')
) ON field_name IN ('Title','URL','Author','Category','Source','Transcript','Hook','Tags','Status','Likes','Comments','Collects','Publish Date','AI Analysis','AI Draft','Notes')
USING first(value);
