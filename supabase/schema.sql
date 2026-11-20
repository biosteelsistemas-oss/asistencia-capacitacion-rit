-- Asistencia Capacitación RIT · Biosteel de Colombia
-- Ejecutar completo en Supabase: SQL Editor → New query → Run.
-- Antes de ejecutar, cambie el PIN de Gestión Humana en la última línea.

create extension if not exists pgcrypto with schema extensions;
create schema if not exists private;

-- Datos de la sesión (una sola fila)
create table if not exists public.sesion (
  id int primary key default 1 check (id = 1),
  fecha date not null default (now() at time zone 'America/Bogota')::date,
  lugar text not null default '',
  facilitador text not null default '',
  horas text not null default ''
);
insert into public.sesion (id) values (1) on conflict do nothing;

-- Registros de asistencia
create table if not exists public.asistencias (
  id uuid primary key default gen_random_uuid(),
  nombre text not null check (length(nombre) between 3 and 120),
  cedula text not null check (cedula ~ '^\d{5,12}$'),
  cargo text not null check (length(cargo) between 2 and 120),
  area text not null check (length(area) between 2 and 120),
  fecha date not null,
  lugar text not null default '',
  facilitador text not null default '',
  horas text not null default '',
  temas text[] not null default array['Reglamento Interno de Trabajo','Uso del celular en el lugar de trabajo'],
  declaracion boolean not null check (declaracion),
  firma text not null check (firma like 'data:image/png;base64,%' and length(firma) < 300000),
  creado timestamptz not null default now(),
  unique (cedula, fecha)
);

-- La fecha y datos de la sesión los pone el servidor, no el navegador
create or replace function private.tomar_sesion() returns trigger
language plpgsql security definer set search_path = public as $$
declare s public.sesion;
begin
  select * into s from public.sesion where id = 1;
  new.fecha := s.fecha; new.lugar := s.lugar; new.facilitador := s.facilitador; new.horas := s.horas;
  new.creado := now();
  return new;
end $$;
drop trigger if exists asistencias_sesion on public.asistencias;
create trigger asistencias_sesion before insert on public.asistencias
  for each row execute function private.tomar_sesion();

-- Seguridad: cualquiera puede firmar y ver los datos de la sesión;
-- nadie puede leer los registros directamente (solo con el PIN, vía funciones).
alter table public.sesion enable row level security;
alter table public.asistencias enable row level security;
drop policy if exists sesion_lectura on public.sesion;
create policy sesion_lectura on public.sesion for select to anon, authenticated using (true);
drop policy if exists asistencias_firmar on public.asistencias;
create policy asistencias_firmar on public.asistencias for insert to anon, authenticated with check (declaracion);
revoke all on public.asistencias from anon, authenticated;
grant insert (nombre, cedula, cargo, area, temas, declaracion, firma) on public.asistencias to anon, authenticated;
revoke all on public.sesion from anon, authenticated;
grant select on public.sesion to anon, authenticated;

-- PIN de Gestión Humana (guardado como hash, fuera de la API)
create table if not exists private.admin (id int primary key default 1 check (id = 1), pin_hash text not null);

create or replace function private.pin_ok(p text) returns boolean
language sql security definer set search_path = private, extensions as $$
  select exists (select 1 from private.admin where id = 1 and pin_hash = crypt(p, pin_hash));
$$;

create or replace function public.admin_verificar(pin text) returns boolean
language sql security definer set search_path = public as $$ select private.pin_ok(pin) $$;

create or replace function public.admin_listar(pin text)
returns setof public.asistencias
language plpgsql security definer set search_path = public as $$
begin
  if not private.pin_ok(pin) then raise exception 'PIN incorrecto' using errcode = '28P01'; end if;
  return query select * from public.asistencias order by fecha desc, creado asc;
end $$;

create or replace function public.admin_eliminar(pin text, registro uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not private.pin_ok(pin) then raise exception 'PIN incorrecto' using errcode = '28P01'; end if;
  delete from public.asistencias where id = registro;
end $$;

create or replace function public.admin_guardar_sesion(pin text, p_fecha date, p_lugar text, p_facilitador text, p_horas text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not private.pin_ok(pin) then raise exception 'PIN incorrecto' using errcode = '28P01'; end if;
  update public.sesion set fecha = coalesce(p_fecha, fecha), lugar = coalesce(p_lugar, ''),
    facilitador = coalesce(p_facilitador, ''), horas = coalesce(p_horas, '') where id = 1;
end $$;

revoke all on function public.admin_verificar(text), public.admin_listar(text), public.admin_eliminar(text, uuid),
  public.admin_guardar_sesion(text, date, text, text, text) from public;
grant execute on function public.admin_verificar(text), public.admin_listar(text), public.admin_eliminar(text, uuid),
  public.admin_guardar_sesion(text, date, text, text, text) to anon, authenticated;

-- ▼▼ CAMBIE ESTE PIN antes de ejecutar (para cambiarlo después, vuelva a ejecutar solo esta línea) ▼▼
insert into private.admin (id, pin_hash) values (1, extensions.crypt('heisa040', extensions.gen_salt('bf')))
  on conflict (id) do update set pin_hash = excluded.pin_hash;
