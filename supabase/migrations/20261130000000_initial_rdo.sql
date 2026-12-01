create extension if not exists pgcrypto;

create table if not exists public.rdos (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  client_id text not null,
  rdo_number text not null,
  rdo_date date,
  obra_nome text not null,
  payload jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (user_id, client_id)
);

create index if not exists rdos_user_date_idx on public.rdos (user_id, rdo_date desc);

alter table public.rdos enable row level security;

drop policy if exists "rdos_select_own" on public.rdos;
create policy "rdos_select_own" on public.rdos for select using (auth.uid() = user_id);

drop policy if exists "rdos_insert_own" on public.rdos;
create policy "rdos_insert_own" on public.rdos for insert with check (auth.uid() = user_id);

drop policy if exists "rdos_update_own" on public.rdos;
create policy "rdos_update_own" on public.rdos for update using (auth.uid() = user_id) with check (auth.uid() = user_id);

drop policy if exists "rdos_delete_own" on public.rdos;
create policy "rdos_delete_own" on public.rdos for delete using (auth.uid() = user_id);

create or replace function public.touch_rdo_updated_at()
returns trigger language plpgsql as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

drop trigger if exists rdos_updated_at on public.rdos;
create trigger rdos_updated_at before update on public.rdos for each row execute function public.touch_rdo_updated_at();
