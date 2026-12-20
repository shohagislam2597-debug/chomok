alter table public.comment_likes add column if not exists reaction text default '❤️';
update public.comment_likes set reaction = '❤️' where reaction is null;
notify pgrst, 'reload schema';
