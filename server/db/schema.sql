-- ============================================================
CREATE TABLE users (
  id            SERIAL PRIMARY KEY,
  email         TEXT NOT NULL UNIQUE,
  password_hash TEXT NOT NULL,
  name          TEXT NOT NULL,
  role          TEXT NOT NULL CHECK (role IN ('coordinator', 'volunteer')),
  created_at    TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE programs (
  id          SERIAL PRIMARY KEY,
  name        TEXT NOT NULL,
  description TEXT NOT NULL DEFAULT '',
  archived_at TIMESTAMPTZ,
  created_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE program_members (
  program_id INT NOT NULL REFERENCES programs(id),
  user_id    INT NOT NULL REFERENCES users(id),
  added_at   TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (program_id, user_id)
);

CREATE TABLE shifts (
  id                 SERIAL PRIMARY KEY,
  program_id         INT  NOT NULL REFERENCES programs(id),
  shift_date         DATE NOT NULL,
  start_time         TIME NOT NULL,
  duration_minutes   INT  NOT NULL CHECK (duration_minutes > 0),
  location           TEXT NOT NULL,
  required_headcount INT  NOT NULL CHECK (required_headcount > 0),

  signup_count       INT  NOT NULL DEFAULT 0 CHECK (signup_count >= 0),

  closed_at          TIMESTAMPTZ,
  alert_dismissed_at TIMESTAMPTZ,
  deleted_at         TIMESTAMPTZ,
  created_at         TIMESTAMPTZ NOT NULL DEFAULT now(),

  status TEXT GENERATED ALWAYS AS (
    CASE
      WHEN closed_at IS NOT NULL             THEN 'closed'
      WHEN signup_count = 0                  THEN 'open'
      WHEN signup_count < required_headcount THEN 'partially_filled'
      ELSE 'filled'
    END
  ) STORED,

  starts_at TIMESTAMP GENERATED ALWAYS AS (shift_date + start_time) STORED,
  ends_at   TIMESTAMP GENERATED ALWAYS AS
            (shift_date + start_time + duration_minutes * INTERVAL '1 minute') STORED
);

CREATE UNIQUE INDEX shifts_unique_slot
  ON shifts (program_id, shift_date, start_time)
  WHERE deleted_at IS NULL;

CREATE INDEX shifts_date_idx ON shifts (shift_date);

-- ============================================================
CREATE TABLE signups (
  id         SERIAL PRIMARY KEY,
  shift_id   INT NOT NULL REFERENCES shifts(id),
  user_id    INT NOT NULL REFERENCES users(id),
  created_by INT NOT NULL REFERENCES users(id),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (shift_id, user_id)
);

CREATE INDEX signups_user_idx ON signups (user_id);

CREATE TABLE shift_events (
  id             BIGSERIAL PRIMARY KEY,
  shift_id       INT  NOT NULL REFERENCES shifts(id),
  event_type     TEXT NOT NULL CHECK (event_type IN
                   ('created', 'edited', 'state_changed', 'signup',
                    'cancellation', 'closed', 'note', 'deleted')),
  actor_id       INT REFERENCES users(id),
  target_user_id INT REFERENCES users(id),
  old_state      TEXT,
  new_state      TEXT,
  note           TEXT,
  created_at     TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX shift_events_shift_idx ON shift_events (shift_id, created_at);

CREATE FUNCTION prevent_event_changes() RETURNS trigger AS $$
BEGIN
  RAISE EXCEPTION 'shift_events is append-only: history cannot be changed';
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER shift_events_no_update_delete
  BEFORE UPDATE OR DELETE ON shift_events
  FOR EACH ROW EXECUTE FUNCTION prevent_event_changes();

CREATE TRIGGER shift_events_no_truncate
  BEFORE TRUNCATE ON shift_events
  FOR EACH STATEMENT EXECUTE FUNCTION prevent_event_changes();

  ALTER TABLE users           ENABLE ROW LEVEL SECURITY;
ALTER TABLE programs        ENABLE ROW LEVEL SECURITY;
ALTER TABLE program_members ENABLE ROW LEVEL SECURITY;
ALTER TABLE shifts          ENABLE ROW LEVEL SECURITY;
ALTER TABLE signups         ENABLE ROW LEVEL SECURITY;
ALTER TABLE shift_events    ENABLE ROW LEVEL SECURITY;