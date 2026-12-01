-- RDO Pro: banco mínimo para autenticação e sincronização por usuário.
-- Execute no SQL Editor do Supabase antes de preencher RDO_CONFIG.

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

create index if not exists rdos_user_date_idx
  on public.rdos (user_id, rdo_date desc);

alter table public.rdos enable row level security;

drop policy if exists "rdos_select_own" on public.rdos;
create policy "rdos_select_own"
  on public.rdos for select
  using (auth.uid() = user_id);

drop policy if exists "rdos_insert_own" on public.rdos;
create policy "rdos_insert_own"
  on public.rdos for insert
  with check (auth.uid() = user_id);

drop policy if exists "rdos_update_own" on public.rdos;
create policy "rdos_update_own"
  on public.rdos for update
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

drop policy if exists "rdos_delete_own" on public.rdos;
create policy "rdos_delete_own"
  on public.rdos for delete
  using (auth.uid() = user_id);

create or replace function public.touch_rdo_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

drop trigger if exists rdos_updated_at on public.rdos;
create trigger rdos_updated_at
before update on public.rdos
for each row execute function public.touch_rdo_updated_at();

-- Estrutura multiobra, permissões, aprovação, modelos e fotos.
create table if not exists public.projects (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references auth.users(id) on delete cascade,
  name text not null,
  client_name text,
  address text,
  status text not null default 'active' check (status in ('active', 'archived')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.project_members (
  project_id uuid not null references public.projects(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  role text not null default 'field' check (role in ('admin', 'engineer', 'field', 'client', 'viewer')),
  created_at timestamptz not null default now(),
  primary key (project_id, user_id)
);

create table if not exists public.rdo_templates (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references auth.users(id) on delete cascade,
  project_id uuid references public.projects(id) on delete cascade,
  name text not null,
  payload jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

alter table public.rdos add column if not exists project_id uuid references public.projects(id) on delete set null;
alter table public.rdos add column if not exists status text not null default 'draft';
alter table public.rdos add column if not exists rejection_reason text;
alter table public.rdos add column if not exists submitted_at timestamptz;
alter table public.rdos add column if not exists approved_at timestamptz;
alter table public.rdos add column if not exists approved_by uuid references auth.users(id) on delete set null;
alter table public.rdos add column if not exists version integer not null default 1;

create index if not exists rdos_project_date_idx on public.rdos (project_id, rdo_date desc);
create index if not exists project_members_user_idx on public.project_members (user_id);

alter table public.projects enable row level security;
alter table public.project_members enable row level security;
alter table public.rdo_templates enable row level security;

drop policy if exists "projects_select_access" on public.projects;
create policy "projects_select_access" on public.projects for select using (
  owner_id = auth.uid() or exists (
    select 1 from public.project_members m where m.project_id = projects.id and m.user_id = auth.uid()
  )
);

drop policy if exists "projects_insert_owner" on public.projects;
create policy "projects_insert_owner" on public.projects for insert with check (owner_id = auth.uid());

drop policy if exists "projects_update_owner" on public.projects;
create policy "projects_update_owner" on public.projects for update using (owner_id = auth.uid()) with check (owner_id = auth.uid());

drop policy if exists "projects_delete_owner" on public.projects;
create policy "projects_delete_owner" on public.projects for delete using (owner_id = auth.uid());

drop policy if exists "members_select_self" on public.project_members;
create policy "members_select_self" on public.project_members for select using (user_id = auth.uid() or exists (select 1 from public.projects p where p.id = project_id and p.owner_id = auth.uid()));

drop policy if exists "members_insert_owner" on public.project_members;
create policy "members_insert_owner" on public.project_members for insert with check (exists (select 1 from public.projects p where p.id = project_id and p.owner_id = auth.uid()));

drop policy if exists "members_update_owner" on public.project_members;
create policy "members_update_owner" on public.project_members for update using (exists (select 1 from public.projects p where p.id = project_id and p.owner_id = auth.uid()));

drop policy if exists "members_delete_owner" on public.project_members;
create policy "members_delete_owner" on public.project_members for delete using (exists (select 1 from public.projects p where p.id = project_id and p.owner_id = auth.uid()));

create or replace function public.add_project_owner_as_member()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  insert into public.project_members (project_id, user_id, role)
  values (new.id, new.owner_id, 'admin')
  on conflict (project_id, user_id) do nothing;
  return new;
end;
$$;

drop trigger if exists projects_owner_member on public.projects;
create trigger projects_owner_member after insert on public.projects for each row execute function public.add_project_owner_as_member();

create or replace function public.invite_project_member(p_project_id uuid, p_email text, p_role text default 'field')
returns json language plpgsql security definer set search_path = public as $$
declare
  target_user uuid;
begin
  if not exists (select 1 from public.projects where id = p_project_id and owner_id = auth.uid()) then
    raise exception 'Sem permissão para gerenciar esta obra';
  end if;
  if p_role not in ('admin', 'engineer', 'field', 'client', 'viewer') then
    raise exception 'Papel inválido';
  end if;
  select id into target_user from auth.users where lower(email) = lower(trim(p_email)) limit 1;
  if target_user is null then
    raise exception 'Usuário ainda não possui cadastro no RDO Pro';
  end if;
  insert into public.project_members (project_id, user_id, role)
  values (p_project_id, target_user, p_role)
  on conflict (project_id, user_id) do update set role = excluded.role;
  return json_build_object('project_id', p_project_id, 'user_id', target_user, 'role', p_role);
end;
$$;

grant execute on function public.invite_project_member(uuid, text, text) to authenticated;

drop policy if exists "rdos_select_own" on public.rdos;
create policy "rdos_select_own" on public.rdos for select using (
  auth.uid() = user_id or exists (select 1 from public.projects p where p.id = rdos.project_id and p.owner_id = auth.uid()) or exists (select 1 from public.project_members m where m.project_id = rdos.project_id and m.user_id = auth.uid())
);

drop policy if exists "rdos_insert_own" on public.rdos;
create policy "rdos_insert_own" on public.rdos for insert with check (
  auth.uid() = user_id and (project_id is null or exists (select 1 from public.projects p where p.id = rdos.project_id and p.owner_id = auth.uid()) or exists (select 1 from public.project_members m where m.project_id = rdos.project_id and m.user_id = auth.uid()))
);

drop policy if exists "rdos_update_own" on public.rdos;
create policy "rdos_update_own" on public.rdos for update using (
  auth.uid() = user_id or exists (select 1 from public.projects p where p.id = rdos.project_id and p.owner_id = auth.uid()) or exists (select 1 from public.project_members m where m.project_id = rdos.project_id and m.user_id = auth.uid() and m.role in ('admin', 'engineer', 'field', 'client'))
) with check (auth.uid() = user_id or exists (select 1 from public.projects p where p.id = rdos.project_id and p.owner_id = auth.uid()) or exists (select 1 from public.project_members m where m.project_id = rdos.project_id and m.user_id = auth.uid()));

drop policy if exists "rdos_delete_own" on public.rdos;
create policy "rdos_delete_own" on public.rdos for delete using (auth.uid() = user_id);

drop policy if exists "templates_own" on public.rdo_templates;
create policy "templates_own" on public.rdo_templates for all using (owner_id = auth.uid()) with check (owner_id = auth.uid());

insert into storage.buckets (id, name, public)
values ('rdo-photos', 'rdo-photos', false)
on conflict (id) do nothing;

drop policy if exists "rdo_photos_select_own" on storage.objects;
create policy "rdo_photos_select_own" on storage.objects for select using (
  bucket_id = 'rdo-photos' and auth.uid()::text = (storage.foldername(name))[1]
);

drop policy if exists "rdo_photos_insert_own" on storage.objects;
create policy "rdo_photos_insert_own" on storage.objects for insert with check (
  bucket_id = 'rdo-photos' and auth.uid()::text = (storage.foldername(name))[1]
);

drop policy if exists "rdo_photos_update_own" on storage.objects;
create policy "rdo_photos_update_own" on storage.objects for update using (
  bucket_id = 'rdo-photos' and auth.uid()::text = (storage.foldername(name))[1]
);

drop policy if exists "rdo_photos_delete_own" on storage.objects;
create policy "rdo_photos_delete_own" on storage.objects for delete using (
  bucket_id = 'rdo-photos' and auth.uid()::text = (storage.foldername(name))[1]
);
