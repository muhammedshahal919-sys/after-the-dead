-- Run this once in the Supabase SQL Editor for the After the Dead project.
create table if not exists public.profiles (
	 id uuid primary key references auth.users(id) on delete cascade,
	 character_name text not null,
	 normalized_name text generated always as (lower(btrim(character_name))) stored,
	 created_at timestamptz not null default now(),
	 constraint profiles_character_name_format check (character_name ~ '^[A-Za-z0-9_]{3,16}$')
);

create unique index if not exists profiles_normalized_name_unique
	on public.profiles (normalized_name);

alter table public.profiles enable row level security;
grant select on public.profiles to authenticated;

drop policy if exists "Players can read their own profile" on public.profiles;
create policy "Players can read their own profile"
	on public.profiles for select
	using (auth.uid() = id);

create or replace function public.claim_character_name(requested_name text)
returns text
language plpgsql
security definer
set search_path = public
as $$
declare
	clean_name text := btrim(requested_name);
begin
	if auth.uid() is null then
		raise exception 'Sign in is required.' using errcode = '28000';
	end if;
	if clean_name !~ '^[A-Za-z0-9_]{3,16}$' then
		raise exception 'Name must use 3–16 letters, numbers, or underscores.' using errcode = '22023';
	end if;
	insert into public.profiles (id, character_name)
	values (auth.uid(), clean_name);
	return clean_name;
end;
$$;

revoke all on function public.claim_character_name(text) from public, anon;
grant execute on function public.claim_character_name(text) to authenticated;
