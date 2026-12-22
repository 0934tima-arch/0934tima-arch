-- 1. Таблица профилей участников
create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  username text not null,
  created_at timestamptz default now()
);

-- Триггер автоматического создания профиля при регистрации
create or replace function public.handle_new_user()
returns trigger as $$
begin
  insert into public.profiles (id, username)
  values (
    new.id,
    coalesce(
      nullif(trim(new.raw_user_meta_data->>'username'), ''),
      split_part(new.email, '@', 1)
    )
  )
  on conflict (id) do nothing;
  return new;
end;
$$ language plpgsql security definer;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute procedure public.handle_new_user();

-- 2. Таблица предложений, законов и достижений
create table if not exists public.proposals (
  id uuid primary key default gen_random_uuid(),
  author_id uuid references public.profiles(id) on delete set null,
  title text not null,
  description text not null,
  category text not null check (category in ('law', 'idea')),
  status text not null default 'voting' check (status in ('voting', 'law_adopted', 'in_progress', 'completed')),
  result_image_url text,
  created_at timestamptz default now(),
  completed_at timestamptz
);

-- 3. Таблица голосов
create table if not exists public.votes (
  id uuid primary key default gen_random_uuid(),
  proposal_id uuid not null references public.proposals(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  vote_stage text not null check (vote_stage in ('approve', 'implement')),
  created_at timestamptz default now(),
  unique (proposal_id, user_id, vote_stage)
);

-- 4. Настройка прав доступа (RLS)
alter table public.profiles enable row level security;
alter table public.proposals enable row level security;
alter table public.votes enable row level security;

create policy "Profiles read" on public.profiles for select to authenticated using (true);
create policy "Profiles upsert" on public.profiles for all to authenticated using (true) with check (true);

create policy "Proposals all" on public.proposals for all to authenticated using (true) with check (true);
create policy "Votes all" on public.votes for all to authenticated using (true) with check (true);

-- 5. Бакет для картинок результатов
insert into storage.buckets (id, name, public)
values ('achievements', 'achievements', true)
on conflict (id) do nothing;

create policy "Achievements public read" on storage.objects for select using (bucket_id = 'achievements');
create policy "Achievements auth upload" on storage.objects for insert to authenticated with check (bucket_id = 'achievements');
