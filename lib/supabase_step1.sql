-- ভিউ গোনার জন্য কলাম ও ফাংশন
alter table public.videos add column if not exists views bigint default 0;
update public.videos set views = 0 where views is null;

create or replace function public.increment_views(vid text)
returns void
language sql
security definer
set search_path = public
as $$
  update public.videos
  set views = coalesce(views, 0) + 1
  where id::text = vid;
$$;

grant execute on function public.increment_views(text) to authenticated, anon;

-- follows টেবিল সবাই পড়তে পারবে (Followers/Following তালিকার জন্য)
alter table public.follows enable row level security;
drop policy if exists "follows readable by all" on public.follows;
create policy "follows readable by all"
on public.follows for select
to authenticated, anon
using (true);
