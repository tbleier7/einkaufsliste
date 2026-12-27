-- =============================================================================
-- Migration: import_template_into_list RPC
--
-- Creates the missing import_template_into_list() PostgreSQL function that
-- merges template items into a shopping list by name (case-insensitive).
--
-- Apply order: run AFTER 05_market_templates.sql (requires market_templates,
-- market_template_items tables and the is_list_member() helper function).
--
-- Safe to re-run: CREATE OR REPLACE is used throughout.
-- =============================================================================


-- ---------------------------------------------------------------------------
-- 1. Unique constraint on items(list_id, name)
--
-- Prevents duplicate item names within a list at the database level.
-- The import function relies on case-insensitive matching (lower(name)) —
-- the partial unique index below enforces uniqueness on the normalised form.
--
-- Using a unique index on lower(name) rather than a plain constraint allows
-- case-insensitive deduplication without requiring a case-insensitive collation
-- on the whole column.
-- ---------------------------------------------------------------------------

CREATE UNIQUE INDEX IF NOT EXISTS items_list_id_lower_name_key
  ON items (list_id, lower(name));


-- ---------------------------------------------------------------------------
-- 2. RPC: import_template_into_list
--
-- Merges template items into a shopping list by name (case-insensitive).
--
-- For each template item:
--   - If an item with the same name (lower-cased, Unicode-aware) already
--     exists in the list → increment quantity and uncheck it.
--   - Otherwise → insert a new item.
--
-- default_order is set to (epoch seconds + sort_position) so newly imported
-- items appear at the bottom of the default sort and retain relative order.
--
-- Race condition note: two concurrent imports of the same template into the
-- same list could both find no existing row for a brand-new item name and
-- both INSERT it. The unique index created above turns this into a constraint
-- violation, which the caller can catch. For a two-user household app the
-- window is negligible and acceptable.
--
-- The SELECT … FOR UPDATE lock on the existing-item path prevents
-- double-increment for items that already exist.
--
-- lower() for German characters: PostgreSQL's built-in lower() uses Unicode
-- code-point mappings (not locale-dependent collation), so Ä→ä, Ö→ö, Ü→ü
-- are handled correctly regardless of the database locale setting.
--
-- SECURITY DEFINER: required to call is_list_member() (which is also
-- SECURITY DEFINER) and to perform writes that bypass RLS inside the loop.
-- Explicit ownership + membership checks replicate what RLS enforces.
-- ---------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION import_template_into_list(
  p_template_id UUID,
  p_list_id     UUID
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
BEGIN
  -- Ownership check on template.
  IF NOT EXISTS (
    SELECT 1
    FROM market_templates
    WHERE id = p_template_id
      AND user_id = v_uid
  ) THEN
    RAISE EXCEPTION 'template not found';
  END IF;

  -- Membership check on target list.
  IF NOT is_list_member(p_list_id) THEN
    RAISE EXCEPTION 'not a list member';
  END IF;

  FOR r IN
    SELECT name, quantity, sort_position
    FROM market_template_items
    WHERE template_id = p_template_id
    ORDER BY sort_position
  LOOP
    -- FOR UPDATE locks the row if it exists, preventing concurrent
    -- double-increments for the same item within this import session.
    SELECT id
    INTO v_existing_id
    FROM items
    WHERE list_id = p_list_id
      AND lower(name) = lower(r.name)
    LIMIT 1
    FOR UPDATE;

    IF v_existing_id IS NULL THEN
      -- New item: insert with quantity from the template.
      INSERT INTO items (list_id, name, is_checked, added_by, default_order, quantity)
      VALUES (
        p_list_id,
        r.name,
        false,
        v_uid,
        v_base + r.sort_position,
        r.quantity
      );
    ELSE
      -- Existing item: add quantity and make sure it is unchecked.
      UPDATE items
      SET quantity   = quantity + r.quantity,
          is_checked = false
      WHERE id = v_existing_id;
    END IF;
  END LOOP;
END $$;
