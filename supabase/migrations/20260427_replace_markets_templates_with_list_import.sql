-- =============================================================================
-- Migration: Replace markets/templates with list-to-list import
--
-- Drops all market and template tables/RPCs and creates the new
-- import_list_into_list() RPC that merges items from one shopping list into
-- another.
--
-- Safe to re-run: DROP IF EXISTS and CREATE OR REPLACE are used throughout.
-- =============================================================================


-- ---------------------------------------------------------------------------
-- 1. Drop old RPCs
-- ---------------------------------------------------------------------------

DROP FUNCTION IF EXISTS import_template_into_list(UUID, UUID);
DROP FUNCTION IF EXISTS save_template_items_order(UUID, UUID[]);
DROP FUNCTION IF EXISTS save_market_item_order(UUID, UUID[]);


-- ---------------------------------------------------------------------------
-- 2. Drop old tables (cascades remove dependent constraints/indexes)
-- ---------------------------------------------------------------------------

DROP TABLE IF EXISTS market_item_order CASCADE;
DROP TABLE IF EXISTS market_template_items CASCADE;
DROP TABLE IF EXISTS market_templates CASCADE;
DROP TABLE IF EXISTS markets CASCADE;


-- ---------------------------------------------------------------------------
-- 3. Unique constraint on items(list_id, lower(name))
--
-- Prevents duplicate item names within a list. The import function relies on
-- case-insensitive matching — this index enforces uniqueness on the normalised
-- form.  CREATE INDEX IF NOT EXISTS is idempotent.
-- ---------------------------------------------------------------------------

CREATE UNIQUE INDEX IF NOT EXISTS items_list_id_lower_name_key
  ON items (list_id, lower(name));


-- ---------------------------------------------------------------------------
-- 4. RPC: import_list_into_list
--
-- Merges all items from p_source_list_id into p_target_list_id.
--
-- For each source item (ordered by default_order ASC):
--   - If an item with the same name (lower-cased) already exists in the
--     target list → increment its quantity by source quantity and uncheck it.
--   - Otherwise → insert a new item with source quantity, is_checked = false,
--     and default_order = epoch_seconds + sort_position (appends to bottom
--     while preserving relative source order).
--
-- Security:
--   Current user must be a member of BOTH lists.
--   SELECT FOR UPDATE prevents concurrent double-increments for existing items.
--   SECURITY DEFINER is required to call the is_list_member() helper.
-- ---------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION import_list_into_list(
  p_source_list_id UUID,
  p_target_list_id UUID
) RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid         UUID   := auth.uid();
  v_base        BIGINT := EXTRACT(EPOCH FROM now())::BIGINT;
  r             RECORD;
  v_existing_id UUID;
  v_pos         INT    := 0;
BEGIN
  -- Membership check on source list.
  IF NOT is_list_member(p_source_list_id) THEN
    RAISE EXCEPTION 'not a member of source list';
  END IF;

  -- Membership check on target list.
  IF NOT is_list_member(p_target_list_id) THEN
    RAISE EXCEPTION 'not a member of target list';
  END IF;

  FOR r IN
    SELECT name, quantity
    FROM items
    WHERE list_id = p_source_list_id
    ORDER BY default_order ASC
  LOOP
    -- FOR UPDATE locks the row if it exists, preventing concurrent
    -- double-increments for the same item within this import session.
    SELECT id
    INTO v_existing_id
    FROM items
    WHERE list_id = p_target_list_id
      AND lower(name) = lower(r.name)
    LIMIT 1
    FOR UPDATE;

    IF v_existing_id IS NULL THEN
      -- New item: insert with source quantity at the bottom.
      INSERT INTO items (list_id, name, is_checked, added_by, default_order, quantity)
      VALUES (
        p_target_list_id,
        r.name,
        false,
        v_uid,
        v_base + v_pos,
        r.quantity
      );
    ELSE
      -- Existing item: add quantity and uncheck.
      UPDATE items
      SET quantity   = quantity + r.quantity,
          is_checked = false
      WHERE id = v_existing_id;
    END IF;

    v_pos := v_pos + 1;
  END LOOP;
END $$;
