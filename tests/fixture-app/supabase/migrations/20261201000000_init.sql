create table public.notes (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users,
  body text not null
);

create table public.profiles (
  id uuid primary key references auth.users,
  email text,
  plan text not null default 'free'
);
alter table public.profiles enable row level security;
create policy "profiles editable" on public.profiles
  for update to authenticated using (true) with check (true);
create policy "own profile" on public.profiles
  for select to authenticated using (id = auth.uid());

create table public.documents (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null,
  title text not null
);
alter table public.documents enable row level security;
create policy "documents in an org" on public.documents
  for select to authenticated using (org_id is not null);
