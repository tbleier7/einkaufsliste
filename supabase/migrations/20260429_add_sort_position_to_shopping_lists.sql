-- Add sort_position column to shopping_lists for drag-and-drop ordering.
-- Default to UNIX epoch seconds of created_at so existing lists get a
-- deterministic initial order without a data migration.
ALTER TABLE shopping_lists
  ADD COLUMN IF NOT EXISTS sort_position INTEGER
    NOT NULL DEFAULT 0;

-- Back-fill: assign each list a sort_position equal to its created_at epoch
-- so the initial order matches what the UI showed before (ordered by created_at).
UPDATE shopping_lists
  SET sort_position = EXTRACT(EPOCH FROM created_at)::INTEGER;
