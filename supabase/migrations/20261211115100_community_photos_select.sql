-- Storage의 삭제(remove)는 select 권한도 필요하다. 글을 지울 때 앱이 본인 사진을 지울 수 있게
-- 본인 폴더만 조회를 허용한다. 다른 사람은 공개 URL로만 읽는다(목록 조회 불가).
create policy "community-photos: 본인 파일 조회"
  on storage.objects for select to authenticated
  using (bucket_id = 'community-photos'
         and (storage.foldername(name))[1] = (select auth.uid())::text);
