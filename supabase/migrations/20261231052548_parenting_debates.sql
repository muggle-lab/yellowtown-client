-- Midnight UTC is 09:00 Asia/Seoul.
create table public.parenting_topics (
  day date primary key, title text not null, intro text not null
);
create table public.parenting_comments (
  id uuid primary key default gen_random_uuid(),
  day date not null references public.parenting_topics,
  author_id uuid not null default auth.uid() references auth.users on delete cascade,
  nickname text not null check(char_length(nickname) between 1 and 60),
  body text not null check(body ~ '[^[:space:]]' and char_length(body)<=1000),
  created_at timestamptz not null default now()
);
create index parenting_comments_day on public.parenting_comments(day,created_at desc);
create index parenting_comments_author on public.parenting_comments(author_id);
alter table public.parenting_topics enable row level security;
alter table public.parenting_comments enable row level security;
revoke all on public.parenting_topics, public.parenting_comments from public, anon, authenticated;
grant select on public.parenting_topics, public.parenting_comments to anon,authenticated;
grant insert(day,nickname,body), delete on public.parenting_comments to authenticated;
create policy published on public.parenting_topics for select to anon,authenticated
  using(day <= (now() at time zone 'UTC')::date);
create policy visible on public.parenting_comments for select to anon,authenticated
  using(day <= (now() at time zone 'UTC')::date and not exists (
    select from public.user_blocks b where b.blocker_id=(select auth.uid()) and b.blocked_id=author_id));
create policy write_today on public.parenting_comments for insert to authenticated
  with check(author_id=(select auth.uid()) and day=(now() at time zone 'UTC')::date);
create policy delete_own on public.parenting_comments for delete to authenticated
  using(author_id=(select auth.uid()));
create view public.parenting_schedule with (security_invoker=true) as
  select (now() at time zone 'UTC')::date as today, now() as server_time,
    (select jsonb_agg(to_jsonb(t) order by day desc) from public.parenting_topics t) as topics;
grant select on public.parenting_schedule to authenticated, anon;

insert into public.parenting_topics(day,title,intro) values
('2027-01-01','아이에게 유튜브, 최대한 늦게 보여주는 게 좋을까요?',E'조금이라도 더 늦게 접하게 하고 싶은 마음과 적당히 보여주면 괜찮다는 생각.\n다들 언제부터, 얼마나 보여주고 계세요?'),
('2027-01-02','아이가 밥을 안 먹으면 좋아하는 음식이라도 따로 해줘야 할까요?',E'애써 차린 밥은 거부하고 좋아하는 반찬만 찾는 아이.\n한 끼라도 든든하게 먹이는 게 우선일까요, 식습관을 위해 기다리는 게 좋을까요?'),
('2027-01-03','주말에도 평일과 같은 시간에 아이를 재워야 할까요?',E'내일은 등원하지 않아도 되는 금요일 밤!\n평소처럼 재우시나요, 아니면 조금 더 늦게까지 함께 시간을 보내시나요?'),
('2027-01-04','아이가 장난감을 사달라고 할 때, 특별한 날이 아니어도 사줘야 할까요?',E'마트에 갈 때마다 장난감 코너 앞에서 멈추는 아이.\n가격이 부담스럽지 않다면 사주시나요? 우리 집만의 기준이 궁금해요.'),
('2027-01-05','식당에서 아이에게 스마트폰을 보여주는 것, 어떻게 생각하세요?',E'오랜만에 가족과 함께하는 외식, 부모도 따뜻한 밥 한 끼 먹고 싶잖아요.\n외식할 때만큼은 영상을 허용해도 괜찮을까요?'),
('2027-01-06','주말마다 아이를 위해 외출해야 할까요? 집에서 쉬어도 충분할까요?',E'다른 가족들의 나들이 사진을 보면 괜히 미안해지는 주말.\n다양한 경험을 위해 밖으로 나가시나요, 집에서 여유롭게 보내시나요?'),
('2027-01-07','아이와 함께 자는 것과 분리수면, 어느 쪽이 더 좋다고 생각하세요?',E'아이와 꼭 붙어 자는 행복도 있지만 혼자 편하게 자고 싶은 날도 있죠.\n우리 집은 어떤 방식으로 자고 있나요? 직접 경험한 장단점도 들려주세요.'),
('2027-01-08','집에서 가까운 유치원 vs 교육 프로그램이 좋은 유치원, 어디를 선택하시겠어요?',E'걸어서 5분 거리의 유치원과 통학차량으로 30분 걸리지만 교육 프로그램이 마음에 드는 유치원.\n두 곳 모두 입학할 수 있다면 어디를 선택하시겠어요?'),
('2027-01-09','5살부터 학원을 보내는 것, 너무 이른 걸까요?',E'주변 친구들이 하나둘 학원에 다니기 시작하면 자연스럽게 고민이 되죠.\n다양한 경험을 시작할 시기일까요, 아직은 자유롭게 놀 시기일까요?'),
('2027-01-10','한글은 초등학교 입학 전에 반드시 떼야 할까요?',E'또래 친구들이 책을 혼자 읽기 시작하면 괜히 마음이 조급해지기도 해요.\n입학 전에 어느 정도까지 읽고 쓸 수 있으면 좋다고 생각하세요?'),
('2027-01-11','경제적 여유가 있다면 영어유치원에 보내고 싶으신가요?',E'교육비에 대한 부담이 전혀 없다고 가정해 볼게요.\n영어를 자연스럽게 접할 수 있는 환경과 일반 유치원의 교육과정 중 어떤 쪽을 선택하시겠어요?'),
('2027-01-12','아이가 유치원에 가기 싫다는 날, 하루쯤 쉬게 해줘도 될까요?',E'아픈 곳은 없지만 오늘은 집에서 엄마 아빠와 있고 싶다는 아이.\n아이의 마음을 받아줘야 할까요, 평소처럼 등원하는 게 좋을까요?'),
('2027-01-13','유치원 하원 후 학원에 보내기 vs 자유롭게 놀게 하기, 어떤 게 좋을까요?',E'태권도, 미술, 피아노 등 경험시켜 주고 싶은 건 참 많아요.\n하원 후 시간을 어떻게 보내는 게 아이에게 가장 좋다고 생각하세요?'),
('2027-01-14','가족여행을 위해 유치원을 며칠씩 결석하는 것, 어떻게 생각하세요?',E'방학보다 한적하고 비용도 저렴한 평일 여행.\n유치원 생활의 연속성과 가족이 함께하는 특별한 경험 중 무엇을 더 중요하게 생각하세요?'),
('2027-01-15','아이가 공공장소에서 떼를 쓰면 바로 훈육해야 할까요? 진정될 때까지 기다려야 할까요?',E'아이는 울고 주변의 시선은 신경 쓰이고, 부모도 당황스러운 순간이죠.\n이럴 때 어떤 순서로 아이의 마음과 행동을 다뤄주시나요?'),
('2027-01-16','아이가 약속을 잘 지켰을 때 물질적인 보상을 해줘도 될까요?',E'“이거 다 하면 장난감 사줄게!” 한 번쯤 해보셨을 말일 수도 있어요.\n좋은 습관을 만드는 동기부여가 될까요, 보상이 있어야만 행동하게 될까요?'),
('2027-01-17','아이가 친구와 다툴 때 부모는 어디까지 개입해야 할까요?',E'놀이터에서 친구와 장난감 하나를 두고 실랑이를 벌이는 아이들.\n스스로 해결하도록 지켜보시나요, 부모가 나서서 조율해 주시나요?'),
('2027-01-18','아이가 잘못했을 때 반드시 그 자리에서 사과하도록 해야 할까요?',E'잘못한 행동에 대해 바로 사과하는 것도 중요하고, 진심으로 이해하는 것도 중요하죠.\n아이가 사과하기 싫다고 버틴다면 어떻게 하시겠어요?'),
('2027-01-19','아이에게 산타클로스가 있다고 언제까지 이야기해도 될까요?',E'어느 날 아이가 진지하게 “산타 할아버지 진짜 있어?”라고 묻는다면?\n조금 더 동심을 지켜주시겠어요, 솔직하게 이야기해 주시겠어요?'),
('2027-01-20','아이가 좋아하는 옷만 고집한다면 매일 같은 옷을 입혀도 될까요?',E'옷장에 예쁜 옷이 가득해도 매일 찾는 건 같은 공주 드레스와 캐릭터 티셔츠.\n아이의 취향을 어디까지 존중해 주고 계세요?'),
('2027-01-21','아이가 집안일을 도와주면 용돈을 주는 것, 어떻게 생각하세요?',E'장난감 정리나 식탁 닦기를 할 때마다 작은 용돈을 준다면 어떨까요?\n경제교육의 기회가 될까요, 가족이라면 자연스럽게 함께해야 하는 일일까요?'),
('2027-01-22','아이 전용 스마트폰은 몇 살부터 필요하다고 생각하세요?',E'연락과 안전을 위해 일찍 사주고 싶은 마음도, 최대한 늦게 사주고 싶은 마음도 있어요.\n우리 아이의 첫 스마트폰은 언제쯤 생각하고 계세요?'),
('2027-01-23','유치원 생일 답례품, 꼭 챙겨야 할까요?',E'친구들에게 받은 답례품은 고맙지만 막상 준비하려면 고민이 많아지죠.\n즐거운 생일 문화라고 생각하시나요, 서로에게 부담이 될 수도 있다고 생각하시나요?'),
('2027-01-24','아이 사진을 부모의 SNS에 올리는 것, 어디까지 괜찮을까요?',E'소중한 성장 기록을 주변 사람들과 나누고 싶은 마음.\n아이가 커서 자신의 사진이 공개된 사실을 알게 된다면 어떨까요? 각자의 공개 기준이 궁금해요.'),
('2027-01-25','아이 친구의 부모와도 친하게 지내야 할까요?',E'하원 후 약속부터 주말 나들이까지 부모의 친분이 아이의 교우관계로 이어지기도 하죠.\n아이를 위해 다른 부모들과 적극적으로 친해질 필요가 있다고 생각하세요?'),
('2027-01-26','아이가 원하는 학원이라도 금방 그만두고 싶어 하면 바로 그만두게 해야 할까요?',E'그렇게 다니고 싶다던 학원을 한 달 만에 그만두고 싶다는 아이.\n아이의 선택을 존중해 주시나요, 조금 더 경험해 볼 수 있도록 설득하시나요?'),
('2027-01-27','가족 외식 장소는 아이가 좋아하는 곳을 우선해야 할까요?',E'부모는 매콤한 음식이 먹고 싶은데 아이는 오늘도 돈가스를 외쳐요.\n가족 모두의 취향이 다를 때 우리 집은 어떻게 메뉴를 결정하나요?'),
('2027-01-28','부모가 각자 주말에 혼자만의 시간을 갖는 것, 얼마나 필요할까요?',E'온 가족이 함께할 수 있는 소중한 주말이지만 부모에게도 충전할 시간이 필요하죠.\n각자 자유시간을 갖는다면 어느 정도가 적당하다고 생각하세요?'),
('2027-01-29','아이 교육에 더 투자하기 vs 가족과 더 많은 경험 쌓기, 어디에 돈을 쓰시겠어요?',E'매달 30만 원의 여유가 더 생긴다면 어떻게 사용하고 싶으세요?\n평소 보내고 싶었던 학원에 등록하시겠어요, 가족여행과 체험활동을 위해 모으시겠어요?'),
('2027-01-30','아이가 하고 싶은 것을 존중하는 것과 부모가 방향을 잡아주는 것, 어디에 더 무게를 두시나요?',E'아이에게 선택할 기회를 주고 싶지만 부모 눈에는 더 좋은 길이 보일 때도 있어요.\n아이의 자율성과 부모의 역할 사이에서 어떤 기준을 가지고 계세요?');
