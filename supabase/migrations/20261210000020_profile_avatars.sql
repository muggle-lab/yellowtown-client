-- 프로필 사진 업로드용 공개 버킷 avatars.
-- 앱은 avatars/<auth.uid()>/<timestamp>.<ext> 경로로 올리고, 공개 URL을
-- 사용자 메타데이터 profile_image_url에 저장한다(profile_image = 'custom').
-- 읽기는 공개 URL로 하므로 select 정책은 두지 않는다(목록 조회 차단).
-- 쓰기·삭제는 본인 폴더만 허용한다. 회원탈퇴 시 delete-account 함수가 폴더를 지운다.
-- 앱은 profile_image(custom·provider·default)를 별도 키로 두어 카카오 로그인이 avatar_url을 갱신해도 고른 사진을 유지한다.

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'avatars',
  'avatars',
  true,
  5242880,
  array['image/jpeg', 'image/png', 'image/webp', 'image/heic']
)
on conflict (id) do update set
  public = excluded.public,
  file_size_limit = excluded.file_size_limit,
  allowed_mime_types = excluded.allowed_mime_types;

create policy "avatars: 본인 폴더에 업로드"
  on storage.objects for insert to authenticated
  with check (
    bucket_id = 'avatars'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  );

create policy "avatars: 본인 파일 삭제"
  on storage.objects for delete to authenticated
  using (
    bucket_id = 'avatars'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  );
