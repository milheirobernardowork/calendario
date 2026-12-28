-- WolfCal: lista de produtos (Nutrição). Pode ser corrido mais do que uma vez.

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

-- Produtos iniciais. Só entra o que ainda não existir (pelo nome).
insert into public.foods (id, user_id, category, name, kcal, protein, carbs, fat, price)
select gen_random_uuid(), u.id, v.category, v.name, v.kcal, v.protein, v.carbs, v.fat, v.price
from (values
  ('Barras proteína', 'NESTLÉ Fitness Protein Bar', 66, 2.4, 8.2, 1.9, '0.45€'),
  ('Barras proteína', 'ALDI Vitalis Protein Bar Baunilha', 160, 15, 7, 5, '1€'),
  ('Barras proteína', 'ALDI High Protein Bar Chocolate/Cookies', 175, 25, 12, 4.7, '1€'),
  ('Snacks', 'PINGO DOCE Snack de Milho (100g)', 375, 8.1, 80, 1.8, ''),
  ('Snacks', 'Kellogg''s High Protein 25% (100g)', 381, 21, 64, 3.1, '1€'),
  ('Snacks', 'MERCADONA Lombo de Peru (100g)', 215, 40, 0.7, 5.8, ''),
  ('Lacticínios', 'CONTINENTE Iogurte Bifidus Triplo 0% (100ml)', 37, 2.4, 5.7, 0.2, '0.35€'),
  ('Lacticínios', 'PINGO DOCE Gelado Go Active Caramelo (100g)', 167, 11, 12, 5, '3.29€'),
  ('Lacticínios', 'MIMOSA Leite Proteína Café s/ Lactose (100ml)', 62, 10, 4.7, 0.2, '« 1€'),
  ('Outros', 'MERCADONA Soja Texturizada (100g)', 361, 50, 13, 8.8, '2.1€')
) as v(category, name, kcal, protein, carbs, fat, price)
cross join (select id from auth.users order by created_at limit 1) u
where not exists (
  select 1 from public.foods f
  where f.user_id = u.id and f.name = v.name and f.deleted_at is null
);
