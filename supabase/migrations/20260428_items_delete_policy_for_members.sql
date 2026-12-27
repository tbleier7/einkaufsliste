-- Allow any list member to delete items that belong to their list.
-- is_list_member(list_id) checks if the calling user has a row in list_members.
CREATE POLICY "items: delete for members"
  ON items
  FOR DELETE
  USING (is_list_member(list_id));
