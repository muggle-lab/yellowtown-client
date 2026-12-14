-- Apply only on insert so older posts can still receive likes and comments.
create policy limit_new_post_photos on public.community_posts
  as restrictive for insert to authenticated
  with check (cardinality(photo_paths) <= 3);
