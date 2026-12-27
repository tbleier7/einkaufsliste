-- RPC: save_list_sort_order
-- Atomically replaces sort_position on shopping_lists rows for the given ids.
-- Only updates rows the calling user is a member of (RLS still applies to
-- the underlying UPDATE, but we add an explicit membership check so an
-- unprivileged caller cannot change positions on lists they cannot see).
CREATE OR REPLACE FUNCTION save_list_sort_order(
  p_list_ids UUID[]
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY INVOKER
AS $$
DECLARE
  v_i INTEGER;
BEGIN
  FOR v_i IN 1..array_length(p_list_ids, 1) LOOP
    UPDATE shopping_lists
       SET sort_position = v_i - 1
     WHERE id = p_list_ids[v_i]
       AND is_list_member(p_list_ids[v_i]);
  END LOOP;
END;
$$;
