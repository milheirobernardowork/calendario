-- WolfCal: pesagens (Corpo). Pode ser corrido mais do que uma vez.

-- Registo do corpo: um dia por linha (pesagem e/ou calorias).
create table if not exists public.body_logs (
  id uuid primary key,
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  day date not null,
  weight numeric,
  fat numeric,
  muscle numeric,
  protein numeric,
  bone numeric,
  calories numeric,
  meals jsonb not null default '{}'::jsonb,
  exercise numeric,
  note text not null default '',
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);

do $$
declare t text;
begin
  foreach t in array array['body_logs'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('drop policy if exists "own %s" on public.%I', t, t);
    execute format(
      'create policy "own %s" on public.%I for all to authenticated '
      'using (user_id = auth.uid()) with check (user_id = auth.uid())', t, t);
    if not exists (
      select 1 from pg_publication_tables
      where pubname = 'supabase_realtime' and tablename = t
    ) then
      execute format('alter publication supabase_realtime add table public.%I', t);
    end if;
  end loop;
end $$;
