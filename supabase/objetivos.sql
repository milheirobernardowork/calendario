-- WolfCal: secção Objetivos. Pode ser corrido mais do que uma vez.

-- Objetivos e ideias a longo prazo.
create table if not exists public.goals (
  id uuid primary key,
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  title text not null default '',
  notes text not null default '',
  idea boolean not null default false,
  area text not null default '',
  due_date date,
  progress integer not null default 0,
  done boolean not null default false,
  done_at timestamptz,
  color integer not null default 8,
  steps jsonb not null default '[]'::jsonb,
  metric text,
  target numeric,
  baseline numeric,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);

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
  foreach t in array array['goals', 'body_logs'] loop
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

-- Pesagens do Excel (weight_tracker_v4). Só entra o dia que ainda não existir.
insert into public.body_logs (id, user_id, day, weight, fat, muscle, protein, bone, calories)
select gen_random_uuid(), u.id, v.day::date, v.weight, v.fat, v.muscle, v.protein, v.bone, v.calories
from (values
  ('2026-09-30', 88.75, 28, 60.75, 18.9, 3.25, null::numeric),
  ('2026-10-01', 88.35, 27.1, 61.09, 19.1, 3.28, null::numeric),
  ('2026-10-03', 86.95, 27.3, 59.94, 19.1, 3.21, null::numeric),
  ('2026-10-05', 87.5, 27, 60.55, 19.1, 3.25, null::numeric),
  ('2026-10-10', 86.75, 27.3, 59.84, 19.1, 3.21, null::numeric),
  ('2026-10-12', 86.45, 26.9, 59.92, 19.2, 3.21, null::numeric),
  ('2026-11-22', 88.65, 28.1, 60.49, 18.9, 3.24, null::numeric),
  ('2026-12-01', 90.95, 30.8, 59.71, 16.2, 3.2, null::numeric)
) as v(day, weight, fat, muscle, protein, bone, calories)
cross join (select id from auth.users order by created_at limit 1) u
where not exists (
  select 1 from public.body_logs b
  where b.user_id = u.id and b.day = v.day::date and b.deleted_at is null
);
