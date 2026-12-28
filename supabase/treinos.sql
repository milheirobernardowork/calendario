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

-- Planos atuais. Só entra o que ainda não existir (pelo nome).
insert into public.workouts (id, user_id, position, name, info, exercises)
select gen_random_uuid(), u.id, v.position, v.name, v.info, v.exercises::jsonb
from (values
  (0, 'Upper Body', 'Warm Up · 3 sets / 10 reps', '[{"name": "Machine Chest Press", "weight": "60 kg"}, {"name": "Machine Bar Pull Down", "weight": "40 kg"}, {"name": "Machine Unilateral Row", "weight": "60/50 kg"}, {"name": "DB Shoulder Press", "weight": "9 kg"}, {"name": "DB Inclined Chest Press", "weight": "12 kg"}, {"name": "DB Chest Fly", "weight": "10 kg"}, {"name": "DB Lateral Raises", "weight": "7 kg"}, {"name": "DB Bicep Curl", "weight": "10 kg"}, {"name": "DB Hammer Curl", "weight": "10 kg"}, {"name": "DB Tricep Extension", "weight": "12 kg"}]'),
  (1, 'Lower Body', 'Warm Up · 3 sets / 10 reps', '[{"name": "DB Deadlift", "weight": "12 kg"}, {"name": "Machine Hip Thrust", "weight": "- kg"}, {"name": "DB Bulgarian Squat", "weight": "6 kg"}, {"name": "DB Front and Lat Lunges", "weight": "6 kg"}, {"name": "Machine Leg Press", "weight": "100 kg"}, {"name": "Machine Leg Curl", "weight": "25 kg"}, {"name": "Machine Calf Press", "weight": "60 kg"}, {"name": "Machine Leg Extension", "weight": "35 kg"}]'),
  (2, 'Core', '3 sets / 15 reps', '[{"name": "Push Ups", "weight": ""}, {"name": "Leg Raises", "weight": ""}, {"name": "Plank", "weight": ""}, {"name": "Bycicle Crunch", "weight": ""}, {"name": "Mountain Climbers", "weight": ""}, {"name": "Sit Ups", "weight": ""}]'),
  (3, 'Mobility', '', '[{"name": "Foot Stretching", "weight": ""}, {"name": "Child & Dog Pose", "weight": ""}, {"name": "Best Stretch", "weight": ""}, {"name": "Hip Stretch", "weight": ""}, {"name": "Adductor Stretch", "weight": ""}, {"name": "Kickbacks", "weight": ""}, {"name": "Quadril Rotation", "weight": ""}, {"name": "Hip Elevation", "weight": ""}, {"name": "Knee Hugging", "weight": ""}, {"name": "90/90", "weight": ""}, {"name": "Squat", "weight": ""}]'),
  (4, 'Foot Strength', '', '[{"name": "Unilat. Balance", "weight": ""}, {"name": "Calf Risers", "weight": ""}, {"name": "Lunge Calf Raise", "weight": ""}, {"name": "Toe Walks", "weight": ""}]')
) as v(position, name, info, exercises)
cross join (select id from auth.users order by created_at limit 1) u
where not exists (
  select 1 from public.workouts w
  where w.user_id = u.id and w.name = v.name and w.deleted_at is null
);
