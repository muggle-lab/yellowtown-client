-- 로그인 전 둘러보기: community_feed 뷰의 liked 열이 community_post_likes를 읽는다.
-- 정책은 authenticated에만 있으므로 anon에게는 행이 보이지 않는다(liked = false).
grant select on public.community_post_likes to anon;
