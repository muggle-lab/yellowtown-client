-- 로그인 전 둘러보기: community_feed·community_comment_list 뷰는 차단 목록(user_blocks)을 함께 읽는다.
-- anon에게 select 권한만 주고 정책은 authenticated에만 있으므로 anon에게는 빈 목록으로 보인다.
grant select on public.user_blocks to anon;
