-- WolfCal: treinos feitos e dores musculares (Fitness). Pode ser corrido
-- mais do que uma vez.

-- Um treino feito, ou (com soreness preenchido) as dores de um dia.
create table if not exists public.training_logs (
  id uuid primary key,
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  day date not null,
  name text not null default '',
  note text not null default '',
  exercises jsonb not null default '[]'::jsonb,
  soreness jsonb,
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);
do $$
begin
  alter table public.training_logs enable row level security;
  drop policy if exists "own training_logs" on public.training_logs;
  create policy "own training_logs" on public.training_logs for all to authenticated
    using (user_id = auth.uid()) with check (user_id = auth.uid());
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime' and tablename = 'training_logs'
  ) then
    alter publication supabase_realtime add table public.training_logs;
  end if;
end $$;
