-- Remove public virtual demo accounts and prevent duplicate real-user content/media.
do $block$
declare j record;
begin
 for j in select jobid from cron.job where jobname like 'eow-demo-%' loop perform cron.unschedule(j.jobid); end loop;
end;
$block$;
drop function if exists public.eow_cron_publish_demo_post();
delete from public.eow_demo_comments;
delete from public.eow_demo_posts;
delete from public.eow_demo_profiles;

alter table public.posts add column if not exists media_hash text;
alter table public.posts add column if not exists content_hash text;
create or replace function public.eow_prepare_post_hashes()
returns trigger language plpgsql set search_path=public,pg_temp as $fn$
begin
 if nullif(trim(coalesce(new.content,'')),'') is not null then new.content_hash:=md5(lower(trim(new.content))); else new.content_hash:=null; end if;
 if new.media_url is not null and nullif(trim(coalesce(new.media_hash,'')),'') is null then
  raise exception 'MEDIA_HASH_REQUIRED: 每个图片或视频必须使用唯一的文件指纹';
 end if;
 return new;
end;
$fn$;
drop trigger if exists eow_prepare_post_hashes on public.posts;
create trigger eow_prepare_post_hashes before insert or update of content,media_url,media_hash on public.posts
for each row execute function public.eow_prepare_post_hashes();
create unique index if not exists eow_posts_unique_content_per_user on public.posts(user_id,content_hash) where content_hash is not null;
create unique index if not exists eow_posts_unique_media_hash on public.posts(media_hash) where media_hash is not null;
create unique index if not exists eow_posts_unique_media_url on public.posts(media_url) where media_url is not null;
