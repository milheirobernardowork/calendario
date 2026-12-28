-- WolfCal: planos de treino (Fitness). Pode ser corrido mais do que uma vez.

-- Planos de treino.
create table if not exists public.workouts (
  id uuid primary key,
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  name text not null default '',
  info text not null default '',
  position integer not null default 0,
  exercises jsonb not null default '[]'::jsonb,
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);
do $$
begin
  alter table public.workouts enable row level security;
  drop policy if exists "own workouts" on public.workouts;
  create policy "own workouts" on public.workouts for all to authenticated
    using (user_id = auth.uid()) with check (user_id = auth.uid());
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime' and tablename = 'workouts'
  ) then
    alter publication supabase_realtime add table public.workouts;
  end if;
end $$;
