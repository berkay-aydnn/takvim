const schemaStatements = [
  '''
  CREATE TABLE IF NOT EXISTS calendars (
    id    text PRIMARY KEY,
    name  text NOT NULL,
    kind  text NOT NULL CHECK (kind IN ('course', 'personal', 'work')),
    color text NOT NULL,
    sort_order integer NOT NULL DEFAULT 0
  )
  ''',
  '''
  CREATE TABLE IF NOT EXISTS templates (
    id                      text PRIMARY KEY,
    title                   text NOT NULL,
    duration_minutes        integer NOT NULL CHECK (duration_minutes > 0),
    calendar_id             text NOT NULL REFERENCES calendars(id),
    color                   text,
    reminder_minutes_before integer,
    sort_order              integer NOT NULL DEFAULT 0
  )
  ''',
  '''
  CREATE TABLE IF NOT EXISTS tasks (
    id                      uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    title                   text NOT NULL CHECK (length(title) BETWEEN 1 AND 200),
    description             text,
    start_at                timestamptz NOT NULL,
    end_at                  timestamptz NOT NULL,
    timezone                text NOT NULL,
    status                  text NOT NULL DEFAULT 'todo'
                            CHECK (status IN ('todo', 'in_progress', 'done', 'cancelled')),
    priority                text NOT NULL DEFAULT 'medium'
                            CHECK (priority IN ('low', 'medium', 'high')),
    calendar_id             text NOT NULL REFERENCES calendars(id),
    color                   text,
    location                text,
    instructor              text,
    reminder_minutes_before integer CHECK (reminder_minutes_before >= 0),
    created_at              timestamptz NOT NULL DEFAULT now(),
    updated_at              timestamptz NOT NULL DEFAULT now(),
    CHECK (end_at > start_at)
  )
  ''',
  'CREATE INDEX IF NOT EXISTS tasks_start_at_idx ON tasks (start_at)',
  '''
  CREATE TABLE IF NOT EXISTS recurrence_rules (
    task_id         uuid PRIMARY KEY REFERENCES tasks(id) ON DELETE CASCADE,
    frequency       text NOT NULL CHECK (frequency IN ('daily', 'weekly', 'monthly')),
    repeat_interval integer NOT NULL DEFAULT 1 CHECK (repeat_interval >= 1),
    by_weekday      text[],
    until           date
  )
  ''',
  '''
  CREATE TABLE IF NOT EXISTS recurrence_exceptions (
    id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    task_id         uuid NOT NULL REFERENCES tasks(id) ON DELETE CASCADE,
    occurrence_date date NOT NULL,
    type            text NOT NULL CHECK (type IN ('cancelled', 'modified')),
    overrides       jsonb,
    UNIQUE (task_id, occurrence_date)
  )
  ''',
  '''
  INSERT INTO calendars (id, name, kind, color, sort_order) VALUES
    ('cal-ders', 'Ders', 'course', '#5DCAA5', 1),
    ('cal-kisisel', 'Kişisel', 'personal', '#7F77DD', 2),
    ('cal-is', 'İş', 'work', '#F0997B', 3)
  ON CONFLICT (id) DO NOTHING
  ''',
  r'''
  DO $$
  BEGIN
    LOCK TABLE templates IN ACCESS EXCLUSIVE MODE;

    IF NOT EXISTS (
      SELECT 1 FROM pg_attribute
      WHERE attrelid = 'templates'::regclass AND attname = 'default_start_time'
        AND NOT attisdropped
    ) THEN
      ALTER TABLE templates ADD COLUMN IF NOT EXISTS default_start_time text;
      ALTER TABLE templates ALTER COLUMN reminder_minutes_before TYPE bigint;

      IF NOT EXISTS (SELECT 1 FROM templates) THEN
        INSERT INTO templates
          (id, title, duration_minutes, calendar_id, color, reminder_minutes_before, sort_order)
        VALUES
          ('tpl-spor', 'Spor', 60, 'cal-kisisel', NULL, 30, 1),
          ('tpl-calis', 'Ders çalış', 90, 'cal-kisisel', '#85B7EB', 10, 2),
          ('tpl-alisveris', 'Alışveriş', 45, 'cal-kisisel', '#ED93B1', NULL, 3),
          ('tpl-toplanti', 'Toplantı', 60, 'cal-is', NULL, 10, 4);
      END IF;
    END IF;

    ALTER TABLE templates ADD COLUMN IF NOT EXISTS description text;
    ALTER TABLE templates ADD COLUMN IF NOT EXISTS location text;
    ALTER TABLE templates ADD COLUMN IF NOT EXISTS instructor text;
    ALTER TABLE templates ADD COLUMN IF NOT EXISTS sub_templates jsonb NOT NULL DEFAULT '[]'::jsonb;
  END;
  $$
  ''',
];
