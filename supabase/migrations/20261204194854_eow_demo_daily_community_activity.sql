-- Applied to production as migration 20261204194854_eow_demo_daily_community_activity.
-- 30 transparent demo profiles receive 3 scheduled posts per UTC day.
-- Media and comments stay isolated in eow_demo_* tables and never affect real-user analytics.
alter table public.eow_demo_posts
  add column if not exists content_type text not null default 'text',
  add column if not exists media_url text,
  add column if not exists publish_day date,
  add column if not exists daily_slot smallint;
create unique index if not exists eow_demo_posts_daily_slot_uq
  on public.eow_demo_posts(demo_user_id,publish_day,daily_slot)
  where publish_day is not null and daily_slot is not null;
create table if not exists public.eow_demo_comments(
  id uuid primary key default gen_random_uuid(),
  demo_post_id uuid not null references public.eow_demo_posts(id) on delete cascade,
  demo_user_id uuid not null references public.eow_demo_profiles(id) on delete cascade,
  content text not null check(char_length(content) between 1 and 600),
  created_at timestamptz not null default now(),
  is_demo boolean not null default true
);
create index if not exists eow_demo_comments_post_created_idx on public.eow_demo_comments(demo_post_id,created_at);
alter table public.eow_demo_comments enable row level security;
drop policy if exists "Public can read demo comments" on public.eow_demo_comments;
create policy "Public can read demo comments" on public.eow_demo_comments for select using(true);
drop policy if exists "Admins manage demo comments" on public.eow_demo_comments;
create policy "Admins manage demo comments" on public.eow_demo_comments for all
 using(exists(select 1 from public.eow_admins a where a.user_id=auth.uid()))
 with check(exists(select 1 from public.eow_admins a where a.user_id=auth.uid()));
drop function if exists public.eow_cron_publish_demo_post();
create function public.eow_cron_publish_demo_post() returns integer
language plpgsql security definer set search_path=public,pg_temp as $f$
declare u record; s int; d date:=(now() at time zone 'UTC')::date; due timestamptz; k text; m text; body text; pid uuid; other_id uuid; n int:=0;
texts text[]:=array['今天给自己留一点慢下来的时间。你们最近怎样安排工作和生活？','最近在 EOW 看到不少有趣分享。你最近学到的一件小事是什么？','周末灵感征集：散步、看展、做饭，或者去附近走走，你会选哪一种？','最近有什么值得推荐的书、电影或音乐？欢迎分享真实感受。','生活里不起眼的小瞬间也值得记录。今天有什么让你开心的事？','想听听大家的效率小技巧：你怎样安排一天中最专注的时间？','最近在整理兴趣清单：阅读、摄影、散步和探索新地方。你喜欢什么？','如果能安排一次短途旅行，你最想去海边、山里还是陌生城市？'];
photos text[]:=array['分享一张日常灵感照片，给平凡的一天留个纪念。','最近喜欢这样的生活氛围，分享给也喜欢摄影的朋友。','随手记录今天看到的小风景。你更喜欢城市还是自然？','生活素材分享：换个角度看看熟悉的日常，也会有新发现。'];
videos text[]:=array['分享一段短视频灵感，忙碌之余也给自己几分钟放松。','看到一个有趣的视频，分享给大家。你平时喜欢看哪类内容？','视频分享时间：欢迎交流你最近收藏的有趣片段。'];
comments text[]:=array['这个角度很有意思，谢谢分享！','我也有类似体验，期待看到后续。','说得很实在，感谢你的推荐。','这个建议值得试试看！','照片/视频氛围很好，让人很放松。','欢迎继续分享，交流起来很开心。'];
begin
 for u in select id from public.eow_demo_profiles order by created_at,id limit 30 loop
  for s in 1..3 loop
   due:=((d::timestamp+make_interval(hours=>case s when 1 then 7 when 2 then 13 else 19 end,mins=>(('x'||substr(md5(u.id::text),1,4))::bit(16)::int%11))) at time zone 'UTC');
   if now()>=due and not exists(select 1 from public.eow_demo_posts p where p.demo_user_id=u.id and p.publish_day=d and p.daily_slot=s) then
    if s=1 then k:='text';m:=null;body:=texts[1+floor(random()*array_length(texts,1))::int];
    elsif (('x'||substr(md5(u.id::text||d::text),1,2))::bit(8)::int%4)<>0 then
     k:='photo';m:=case (('x'||substr(md5(u.id::text),5,2))::bit(8)::int%4)
      when 0 then 'https://images.unsplash.com/photo-1500530855697-b586d89ba3ee?w=1200'
      when 1 then 'https://images.unsplash.com/photo-1470770841072-f978cf4d019e?w=1200'
      when 2 then 'https://images.unsplash.com/photo-1490750967868-88aa4486c946?w=1200'
      else 'https://images.unsplash.com/photo-1500534623283-312aade485b7?w=1200' end;
     body:=photos[1+floor(random()*array_length(photos,1))::int];
    else k:='video';m:='https://storage.googleapis.com/gtv-videos-bucket/sample/ForBiggerJoyrides.mp4';body:=videos[1+floor(random()*array_length(videos,1))::int];end if;
    insert into public.eow_demo_posts(demo_user_id,content,content_type,media_url,publish_day,daily_slot)
     values(u.id,body,k,m,d,s) returning id into pid;
    n:=n+1;
    select id into other_id from public.eow_demo_profiles where id<>u.id order by random() limit 1;
    if other_id is not null then
     insert into public.eow_demo_comments(demo_post_id,demo_user_id,content)
      values(pid,other_id,comments[1+floor(random()*array_length(comments,1))::int]);
    end if;
   end if;
  end loop;
 end loop;
 return n;
end;$f$;
do $b$ declare j record; begin
 for j in select jobid from cron.job where jobname in('eow-demo-post-every-12-hours','eow-demo-content-every-5-minutes') loop perform cron.unschedule(j.jobid);end loop;
 perform cron.schedule('eow-demo-content-every-5-minutes','*/5 * * * *','select public.eow_cron_publish_demo_post();');
end;$b$;
select public.eow_cron_publish_demo_post();
