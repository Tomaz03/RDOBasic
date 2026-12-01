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
declare target_user uuid;
begin
  if not exists (select 1 from public.projects where id = p_project_id and owner_id = auth.uid()) then raise exception 'Sem permissão para gerenciar esta obra'; end if;
  if p_role not in ('admin', 'engineer', 'field', 'client', 'viewer') then raise exception 'Papel inválido'; end if;
  select id into target_user from auth.users where lower(email) = lower(trim(p_email)) limit 1;
  if target_user is null then raise exception 'Usuário ainda não possui cadastro no RDO Pro'; end if;
  insert into public.project_members (project_id, user_id, role)
  values (p_project_id, target_user, p_role)
  on conflict (project_id, user_id) do update set role = excluded.role;
  return json_build_object('project_id', p_project_id, 'user_id', target_user, 'role', p_role);
end;
$$;

grant execute on function public.invite_project_member(uuid, text, text) to authenticated;
