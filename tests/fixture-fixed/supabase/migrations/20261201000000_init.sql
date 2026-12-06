create table public.notes (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users,
  body text not null
);
alter table public.notes enable row level security;
create policy "own notes" on public.notes
  for all to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));

create table public.profiles (
  id uuid primary key references auth.users,
  email text,
  plan text not null default 'free'
);
alter table public.profiles enable row level security;
create policy "own profile" on public.profiles
  for select to authenticated using (id = (select auth.uid()));
-- plan is written only by the webhook (service role), so there is no update policy.

create table public.org_members (
  org_id uuid not null,
  user_id uuid not null references auth.users,
  primary key (org_id, user_id)
);
alter table public.org_members enable row level security;
create policy "own memberships" on public.org_members
  for select to authenticated using (user_id = (select auth.uid()));

create table public.documents (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null,
  title text not null
);
alter table public.documents enable row level security;
create policy "documents of my orgs" on public.documents
  for select to authenticated using (
    exists (
      select 1 from public.org_members m
      where m.org_id = documents.org_id and m.user_id = (select auth.uid())
    )
  );

create table public.stripe_events (
  id text primary key,
  received_at timestamptz not null default now()
);
alter table public.stripe_events enable row level security;
-- no policies: only the service role reads or writes it.
