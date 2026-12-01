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
create policy "projects_select_access" on public.projects for select using (owner_id = auth.uid() or exists (select 1 from public.project_members m where m.project_id = projects.id and m.user_id = auth.uid()));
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

drop policy if exists "rdos_select_own" on public.rdos;
create policy "rdos_select_own" on public.rdos for select using (auth.uid() = user_id or exists (select 1 from public.projects p where p.id = rdos.project_id and p.owner_id = auth.uid()) or exists (select 1 from public.project_members m where m.project_id = rdos.project_id and m.user_id = auth.uid()));
drop policy if exists "rdos_insert_own" on public.rdos;
create policy "rdos_insert_own" on public.rdos for insert with check (auth.uid() = user_id and (project_id is null or exists (select 1 from public.projects p where p.id = rdos.project_id and p.owner_id = auth.uid()) or exists (select 1 from public.project_members m where m.project_id = rdos.project_id and m.user_id = auth.uid())));
drop policy if exists "rdos_update_own" on public.rdos;
create policy "rdos_update_own" on public.rdos for update using (auth.uid() = user_id or exists (select 1 from public.projects p where p.id = rdos.project_id and p.owner_id = auth.uid()) or exists (select 1 from public.project_members m where m.project_id = rdos.project_id and m.user_id = auth.uid() and m.role in ('admin', 'engineer', 'field', 'client'))) with check (auth.uid() = user_id or exists (select 1 from public.projects p where p.id = rdos.project_id and p.owner_id = auth.uid()) or exists (select 1 from public.project_members m where m.project_id = rdos.project_id and m.user_id = auth.uid()));
drop policy if exists "rdos_delete_own" on public.rdos;
create policy "rdos_delete_own" on public.rdos for delete using (auth.uid() = user_id);

drop policy if exists "templates_own" on public.rdo_templates;
create policy "templates_own" on public.rdo_templates for all using (owner_id = auth.uid()) with check (owner_id = auth.uid());

insert into storage.buckets (id, name, public) values ('rdo-photos', 'rdo-photos', false) on conflict (id) do nothing;
drop policy if exists "rdo_photos_select_own" on storage.objects;
create policy "rdo_photos_select_own" on storage.objects for select using (bucket_id = 'rdo-photos' and auth.uid()::text = (storage.foldername(name))[1]);
drop policy if exists "rdo_photos_insert_own" on storage.objects;
create policy "rdo_photos_insert_own" on storage.objects for insert with check (bucket_id = 'rdo-photos' and auth.uid()::text = (storage.foldername(name))[1]);
drop policy if exists "rdo_photos_update_own" on storage.objects;
create policy "rdo_photos_update_own" on storage.objects for update using (bucket_id = 'rdo-photos' and auth.uid()::text = (storage.foldername(name))[1]);
drop policy if exists "rdo_photos_delete_own" on storage.objects;
create policy "rdo_photos_delete_own" on storage.objects for delete using (bucket_id = 'rdo-photos' and auth.uid()::text = (storage.foldername(name))[1]);
