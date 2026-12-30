-- Agenda: esquema da base de dados.
-- Corre este ficheiro uma vez em Supabase → SQL Editor.

create table if not exists public.events (
  id uuid primary key,
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  title text not null default '',
  notes text not null default '',
  start_at timestamptz not null,
  end_at timestamptz not null,
  all_day boolean not null default false,
  color integer not null default 0,
  recurrence jsonb,
  category text,
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);

create table if not exists public.tasks (
  id uuid primary key,
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  title text not null default '',
  notes text not null default '',
  due_date date,
  done boolean not null default false,
  active boolean not null default false,
  priority integer not null default 0,
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);

-- Colunas acrescentadas depois da primeira versão.
alter table public.tasks add column if not exists active boolean not null default false;
alter table public.tasks add column if not exists future boolean not null default false;
alter table public.tasks add column if not exists created_at timestamptz;
alter table public.events add column if not exists recurrence jsonb;
alter table public.events add column if not exists created_at timestamptz;
alter table public.events add column if not exists category text;

-- Colunas da página Eventos (ex.: "Corridas").
create table if not exists public.categories (
  id uuid primary key,
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  name text not null default '',
  position integer not null default 0,
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);
alter table public.categories enable row level security;
drop policy if exists "own categories" on public.categories;
create policy "own categories" on public.categories
  for all to authenticated
  using (user_id = auth.uid())
  with check (user_id = auth.uid());

create index if not exists events_user_idx on public.events (user_id);
create index if not exists tasks_user_idx on public.tasks (user_id);

-- Cada utilizador só vê e altera os seus próprios dados.
alter table public.events enable row level security;
alter table public.tasks enable row level security;

drop policy if exists "own events" on public.events;
create policy "own events" on public.events
  for all to authenticated
  using (user_id = auth.uid())
  with check (user_id = auth.uid());

drop policy if exists "own tasks" on public.tasks;
create policy "own tasks" on public.tasks
  for all to authenticated
  using (user_id = auth.uid())
  with check (user_id = auth.uid());

-- Sincronização em tempo real entre dispositivos.
do $$
begin
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime' and tablename = 'events'
  ) then
    alter publication supabase_realtime add table public.events;
  end if;
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime' and tablename = 'tasks'
  ) then
    alter publication supabase_realtime add table public.tasks;
  end if;
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime' and tablename = 'categories'
  ) then
    alter publication supabase_realtime add table public.categories;
  end if;
end $$;

-- Workspace: páginas de notas (blocos em JSON), arrumadas em pastas.
create table if not exists public.pages (
  id uuid primary key,
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  title text not null default '',
  folder text not null default '',
  color integer not null default 0,
  position integer not null default 0,
  blocks jsonb not null default '[]'::jsonb,
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);
alter table public.pages enable row level security;
drop policy if exists "own pages" on public.pages;
create policy "own pages" on public.pages
  for all to authenticated
  using (user_id = auth.uid())
  with check (user_id = auth.uid());
do $$
begin
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime' and tablename = 'pages'
  ) then
    alter publication supabase_realtime add table public.pages;
  end if;
end $$;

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

-- Produtos com informação nutricional (página Nutrição).
create table if not exists public.foods (
  id uuid primary key,
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  name text not null default '',
  category text not null default '',
  kcal numeric,
  protein numeric,
  carbs numeric,
  fat numeric,
  price text not null default '',
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);
do $$
begin
  alter table public.foods enable row level security;
  drop policy if exists "own foods" on public.foods;
  create policy "own foods" on public.foods for all to authenticated
    using (user_id = auth.uid()) with check (user_id = auth.uid());
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime' and tablename = 'foods'
  ) then
    alter publication supabase_realtime add table public.foods;
  end if;
end $$;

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
