-- Allow list members to delete a shopping list they belong to.
-- Related rows in list_members and items are removed automatically via
-- their ON DELETE CASCADE foreign keys, so no extra DELETE policies are needed
-- on those tables for the cascade path.

CREATE POLICY "lists: delete for members"
  ON public.shopping_lists
  FOR DELETE
  USING (public.is_list_member(id));
