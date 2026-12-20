-- প্রোফাইলের নতুন ডিজাইনের জন্য কলাম
alter table public.profiles add column if not exists cover_url text;
alter table public.profiles add column if not exists last_seen_at timestamptz;
alter table public.profiles add column if not exists inbox_seen_at timestamptz;
alter table public.videos add column if not exists is_pinned boolean default false;
alter table public.videos add column if not exists privacy text default 'public';

-- নিজের ভিডিও পিন/ডিলিট করতে পারার অনুমতি
alter table public.videos enable row level security;
drop policy if exists "owner updates own videos" on public.videos;
create policy "owner updates own videos"
on public.videos for update to authenticated
using (auth.uid() = user_id) with check (auth.uid() = user_id);

drop policy if exists "owner deletes own videos" on public.videos;
create policy "owner deletes own videos"
on public.videos for delete to authenticated
using (auth.uid() = user_id);
