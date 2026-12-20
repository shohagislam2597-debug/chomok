-- স্টোরি সিস্টেম (বারবার চালানো নিরাপদ)

-- ১) স্টোরি টেবিল
create table if not exists public.stories (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid(),
  media_url text not null,
  media_type text not null default 'image',
  caption text,
  created_at timestamptz not null default now(),
  expires_at timestamptz not null default (now() + interval '24 hours')
);
create index if not exists stories_user_idx on public.stories (user_id, created_at);

alter table public.stories enable row level security;

drop policy if exists "stories readable" on public.stories;
create policy "stories readable"
on public.stories for select to authenticated
using (expires_at > now());

drop policy if exists "stories insert own" on public.stories;
create policy "stories insert own"
on public.stories for insert to authenticated
with check (auth.uid() = user_id);

drop policy if exists "stories delete own" on public.stories;
create policy "stories delete own"
on public.stories for delete to authenticated
using (auth.uid() = user_id);

-- ২) কে কোন স্টোরি দেখেছে
create table if not exists public.story_views (
  story_id uuid not null references public.stories(id) on delete cascade,
  viewer_id uuid not null default auth.uid(),
  created_at timestamptz not null default now(),
  primary key (story_id, viewer_id)
);

alter table public.story_views enable row level security;

drop policy if exists "story views readable" on public.story_views;
create policy "story views readable"
on public.story_views for select to authenticated
using (
  viewer_id = auth.uid()
  or exists (
    select 1 from public.stories s
    where s.id = story_id and s.user_id = auth.uid()
  )
);

drop policy if exists "story views insert own" on public.story_views;
create policy "story views insert own"
on public.story_views for insert to authenticated
with check (viewer_id = auth.uid());

-- ৩) ছবি/ভিডিওর বাকেট
insert into storage.buckets (id, name, public)
values ('stories', 'stories', true)
on conflict (id) do update set public = true;

drop policy if exists "stories files upload" on storage.objects;
create policy "stories files upload"
on storage.objects for insert to authenticated
with check (bucket_id = 'stories');

drop policy if exists "stories files read" on storage.objects;
create policy "stories files read"
on storage.objects for select to anon, authenticated
using (bucket_id = 'stories');

drop policy if exists "stories files delete" on storage.objects;
create policy "stories files delete"
on storage.objects for delete to authenticated
using (bucket_id = 'stories' and owner = auth.uid());

notify pgrst, 'reload schema';
