-- NOTA: este archivo fue el borrador. El esquema YA ESTA APLICADO en el
-- proyecto Supabase solua-studio, con pequenos ajustes (valores sin acento en
-- los campos de tipo, funciones con search_path fijo y permisos afinados).
-- La version autoritativa son las migraciones guardadas en Supabase.

-- ============================================================
-- SOLÜA Studio · Esquema de base de datos
-- Proyecto Supabase sugerido: solua-studio (separado de ZA&ZA)
--
-- Qué hace este archivo:
--   1. Crea las tablas de operación del estudio.
--   2. Impide, desde la base de datos, empalmar sesiones en la
--      misma máquina o con la misma instructora.
--   3. Activa seguridad por filas (RLS) con tres perfiles reales:
--      dirección, recepción e instructora.
--   4. Deja el consumo de sesiones del paquete en funciones
--      controladas, para que el saldo nunca quede inconsistente.
-- ============================================================

create extension if not exists btree_gist;

-- ------------------------------------------------------------
-- 1 · PERFILES (quién puede entrar y con qué permisos)
--     Cada fila se liga a un usuario real de Supabase Auth.
-- ------------------------------------------------------------
create table if not exists public.perfiles (
  id          uuid primary key references auth.users(id) on delete cascade,
  nombre      text not null,
  rol         text not null default 'instructor'
              check (rol in ('direccion','recepcion','instructor','externo')),
  telefono    text,
  activo      boolean not null default true,
  creado_en   timestamptz not null default now()
);
comment on table public.perfiles is
  'Perfil de cada persona del estudio. El rol define los permisos reales, no la vista.';

-- Rol de quien hace la petición. SECURITY DEFINER para que las
-- políticas puedan leerlo sin provocar recursión sobre perfiles.
create or replace function public.rol_actual()
returns text
language sql
stable
security definer
set search_path = public
as $$
  select rol from public.perfiles where id = auth.uid() and activo
$$;

create or replace function public.es_direccion() returns boolean
language sql stable as $$ select public.rol_actual() = 'direccion' $$;

create or replace function public.es_mostrador() returns boolean
language sql stable as $$ select public.rol_actual() in ('direccion','recepcion') $$;

create or replace function public.es_equipo() returns boolean
language sql stable as $$ select public.rol_actual() in ('direccion','recepcion','instructor') $$;

-- Alta automática de perfil al registrarse un usuario nuevo.
-- Entra como 'instructor' (el perfil con menos permisos); dirección lo ajusta.
create or replace function public.alta_perfil()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into public.perfiles (id, nombre, rol)
  values (new.id, coalesce(new.raw_user_meta_data->>'nombre', split_part(new.email,'@',1)), 'instructor')
  on conflict (id) do nothing;
  return new;
end $$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.alta_perfil();

-- ------------------------------------------------------------
-- 2 · CATÁLOGOS (espacio, servicios, paquetes)
-- ------------------------------------------------------------
create table if not exists public.espacios (
  id          uuid primary key default gen_random_uuid(),
  nombre      text not null,
  tipo        text not null check (tipo in ('gyrotonic','piso','wellness')),
  capacidad   int  not null default 1 check (capacidad > 0),
  activo      boolean not null default true,
  nota        text,
  orden       int not null default 0
);
comment on table public.espacios is
  'Máquinas de Gyrotonic, área de piso y sala privada de wellness.';

create table if not exists public.servicios (
  id            uuid primary key default gen_random_uuid(),
  nombre        text not null,
  duracion_min  int  not null default 55 check (duracion_min between 15 and 240),
  capacidad     int  not null default 1  check (capacidad > 0),
  precio        numeric(10,2) not null default 0,
  elemento      text not null default 'agua'
                check (elemento in ('tierra','agua','aire','fuego')),
  tipo_espacio  text not null check (tipo_espacio in ('gyrotonic','piso','wellness')),
  activo        boolean not null default true,
  nota          text
);
comment on column public.servicios.precio is
  'Precio de referencia. La estructura definitiva está pendiente (Master Brief §14-15).';

create table if not exists public.paquetes (
  id            uuid primary key default gen_random_uuid(),
  nombre        text not null,
  sesiones      int  not null check (sesiones > 0),
  vigencia_dias int  not null default 30 check (vigencia_dias > 0),
  precio        numeric(10,2) not null default 0,
  tipo          text not null default 'pack' check (tipo in ('pack','monthly')),
  activo        boolean not null default true,
  nota          text
);
comment on table public.paquetes is
  'Catálogo que My SOLÜA muestra a las clientas. Mismos nombres que el prototipo V12.';

-- ------------------------------------------------------------
-- 3 · CLIENTES
-- ------------------------------------------------------------
create table if not exists public.clientes (
  id          uuid primary key default gen_random_uuid(),
  nombre      text not null,
  telefono    text,
  email       text,
  desde       date not null default current_date,
  experiencia text,
  salud       text,
  nota        text,
  estado      text not null default 'activo' check (estado in ('activo','inactivo')),
  usuario_id  uuid references auth.users(id) on delete set null,
  creado_en   timestamptz not null default now()
);
comment on column public.clientes.salud is
  'Lesiones, cirugías o indicaciones médicas. Se muestra al abrir la ficha.';
comment on column public.clientes.usuario_id is
  'Liga con la cuenta de My SOLÜA cuando la clienta se registre en la app.';

create index if not exists clientes_nombre_idx on public.clientes (lower(nombre));

-- ------------------------------------------------------------
-- 4 · VENTAS Y SALDO DE SESIONES
-- ------------------------------------------------------------
create table if not exists public.ventas (
  id          uuid primary key default gen_random_uuid(),
  cliente_id  uuid not null references public.clientes(id) on delete restrict,
  paquete_id  uuid not null references public.paquetes(id) on delete restrict,
  fecha       date not null default current_date,
  monto       numeric(10,2) not null default 0,
  metodo      text not null default 'Efectivo',
  sesiones    int  not null check (sesiones > 0),
  restantes   int  not null check (restantes >= 0),
  vence       date not null,
  nota        text,
  creado_por  uuid references auth.users(id),
  creado_en   timestamptz not null default now(),
  constraint restantes_no_excede check (restantes <= sesiones)
);
create index if not exists ventas_cliente_idx on public.ventas (cliente_id, vence desc);

create table if not exists public.movimientos (
  id          uuid primary key default gen_random_uuid(),
  cliente_id  uuid not null references public.clientes(id) on delete cascade,
  venta_id    uuid references public.ventas(id) on delete set null,
  sesion_id   uuid,
  fecha       date not null default current_date,
  tipo        text not null check (tipo in ('Compra','Consumo','Devolución','Renovación')),
  cantidad    int  not null,
  descripcion text,
  sin_paquete boolean not null default false,
  creado_por  uuid references auth.users(id),
  creado_en   timestamptz not null default now()
);
comment on table public.movimientos is
  'Bitácora del saldo: cada compra, consumo y devolución de sesiones.';
create index if not exists movimientos_cliente_idx on public.movimientos (cliente_id, creado_en desc);

-- ------------------------------------------------------------
-- 5 · AGENDA
--     El rango se calcula solo y las restricciones EXCLUDE
--     impiden empalmes a nivel base de datos.
-- ------------------------------------------------------------
create table if not exists public.sesiones (
  id            uuid primary key default gen_random_uuid(),
  fecha         date not null,
  hora          time not null,
  duracion_min  int  not null default 55 check (duracion_min between 15 and 240),
  servicio_id   uuid references public.servicios(id) on delete restrict,
  espacio_id    uuid not null references public.espacios(id) on delete restrict,
  instructor_id uuid references public.perfiles(id) on delete set null,
  estado        text not null default 'reservada'
                check (estado in ('reservada','confirmada','asistio','no_asistio','cancelada','bloqueo')),
  nota          text,
  creado_por    uuid references auth.users(id),
  creado_en     timestamptz not null default now(),
  rango         tsrange generated always as (
                  tsrange((fecha + hora), (fecha + hora + make_interval(mins => duracion_min)), '[)')
                ) stored
);
create index if not exists sesiones_fecha_idx on public.sesiones (fecha, hora);

-- Una máquina no puede tener dos sesiones encimadas.
alter table public.sesiones drop constraint if exists sesiones_espacio_sin_empalme;
alter table public.sesiones add constraint sesiones_espacio_sin_empalme
  exclude using gist (espacio_id with =, rango with &&)
  where (estado <> 'cancelada');

-- Una instructora no puede estar en dos lugares a la vez.
alter table public.sesiones drop constraint if exists sesiones_instructor_sin_empalme;
alter table public.sesiones add constraint sesiones_instructor_sin_empalme
  exclude using gist (instructor_id with =, rango with &&)
  where (estado <> 'cancelada' and instructor_id is not null);

create table if not exists public.sesion_clientes (
  sesion_id  uuid not null references public.sesiones(id) on delete cascade,
  cliente_id uuid not null references public.clientes(id) on delete cascade,
  consumido  boolean not null default false,
  primary key (sesion_id, cliente_id)
);
comment on column public.sesion_clientes.consumido is
  'true cuando esta sesión ya descontó una clase del paquete de esa persona.';

-- No agendar a la misma clienta en dos sesiones encimadas.
create or replace function public.valida_cliente_sin_empalme()
returns trigger
language plpgsql
as $$
declare choque record;
begin
  select s.fecha, s.hora into choque
  from public.sesion_clientes sc
  join public.sesiones s on s.id = sc.sesion_id
  join public.sesiones nueva on nueva.id = new.sesion_id
  where sc.cliente_id = new.cliente_id
    and sc.sesion_id <> new.sesion_id
    and s.estado <> 'cancelada'
    and s.rango && nueva.rango
  limit 1;

  if found then
    raise exception 'Esa persona ya tiene una sesión el % a las %', choque.fecha, choque.hora
      using errcode = 'exclusion_violation';
  end if;
  return new;
end $$;

drop trigger if exists sesion_clientes_sin_empalme on public.sesion_clientes;
create trigger sesion_clientes_sin_empalme
  before insert or update on public.sesion_clientes
  for each row execute function public.valida_cliente_sin_empalme();

-- ------------------------------------------------------------
-- 6 · INTERESADAS Y LISTA DE ESPERA
-- ------------------------------------------------------------
create table if not exists public.interesados (
  id       uuid primary key default gen_random_uuid(),
  nombre   text not null,
  telefono text,
  origen   text not null default 'Otro',
  interes  text,
  estado   text not null default 'nuevo'
           check (estado in ('nuevo','contactado','intro','convertido','perdido')),
  fecha    date not null default current_date,
  nota     text,
  creado_por uuid references auth.users(id)
);

create table if not exists public.lista_espera (
  id         uuid primary key default gen_random_uuid(),
  cliente_id uuid not null references public.clientes(id) on delete cascade,
  fecha      date not null,
  hora       time not null,
  nota       text,
  avisado    boolean not null default false,
  creado_en  timestamptz not null default now()
);

-- ------------------------------------------------------------
-- 7 · AJUSTES, DECISIONES Y BITÁCORA
-- ------------------------------------------------------------
create table if not exists public.ajustes (
  id                  int primary key default 1 check (id = 1),
  nombre_estudio      text not null default 'SOLÜA',
  descriptor          text not null default 'Movement Studio',
  ciudad              text not null default 'Monterrey',
  abre                time not null default '06:00',
  cierra              time not null default '21:00',
  bloque_min          int  not null default 60,
  dias_cerrados       int[] not null default '{}',
  horas_cancelacion   int  not null default 24,
  tolerancia_min      int  not null default 10,
  credito_cancel_previa text not null default 'devolver'
                      check (credito_cancel_previa in ('devolver','consumir')),
  texto_politica      text not null,
  texto_espera        text not null,
  texto_cancel_previa text not null,
  actualizado_en      timestamptz not null default now()
);
comment on table public.ajustes is
  'Una sola fila. El texto de política debe coincidir con el que ve la clienta en My SOLÜA.';

create table if not exists public.decisiones (
  id     uuid primary key default gen_random_uuid(),
  texto  text not null,
  hecho  boolean not null default false,
  orden  int not null default 0
);
comment on table public.decisiones is 'Pendientes del Master Brief §18.';

create table if not exists public.bitacora (
  id      uuid primary key default gen_random_uuid(),
  ts      timestamptz not null default now(),
  quien   uuid references auth.users(id),
  nombre  text,
  accion  text not null
);
create index if not exists bitacora_ts_idx on public.bitacora (ts desc);

-- ------------------------------------------------------------
-- 8 · OPERACIONES CONTROLADAS
--     El saldo solo se mueve por estas funciones, para que
--     sesión, paquete y movimientos siempre coincidan.
-- ------------------------------------------------------------

-- Registra qué pasó con una sesión y ajusta el saldo según la política.
create or replace function public.registrar_estado_sesion(
  p_sesion uuid,
  p_estado text
) returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  s            public.sesiones%rowtype;
  cfg          public.ajustes%rowtype;
  horas_faltan numeric;
  consumir     boolean;
  devolver     boolean;
  sc           record;
  v            public.ventas%rowtype;
  etiqueta     text;
begin
  if not public.es_equipo() then
    raise exception 'Sin permiso para registrar sesiones';
  end if;

  select * into s from public.sesiones where id = p_sesion for update;
  if not found then raise exception 'Sesión no encontrada'; end if;

  -- La instructora solo registra sus propias sesiones.
  if public.rol_actual() = 'instructor' and s.instructor_id is distinct from auth.uid() then
    raise exception 'Solo puedes registrar las sesiones que impartes';
  end if;

  select * into cfg from public.ajustes where id = 1;
  horas_faltan := extract(epoch from ((s.fecha + s.hora) - now())) / 3600;

  consumir := false;
  devolver := false;

  if p_estado in ('asistio','no_asistio') then
    consumir := true;
    etiqueta := case when p_estado = 'asistio' then 'Asistencia' else 'Inasistencia' end;
  elsif p_estado = 'cancelada' then
    if horas_faltan < cfg.horas_cancelacion then
      consumir := true;                        -- fuera de plazo: cuenta como usada
      etiqueta := 'Cancelación fuera de plazo';
    elsif cfg.credito_cancel_previa = 'consumir' then
      consumir := true;
      etiqueta := 'Cancelación';
    else
      devolver := true;
      etiqueta := 'Cancelación con anticipación';
    end if;
  else
    devolver := true;                          -- volver a reservada/confirmada corrige
    etiqueta := 'Corrección de registro';
  end if;

  for sc in select * from public.sesion_clientes where sesion_id = s.id loop
    if consumir and not sc.consumido then
      select * into v from public.ventas
        where cliente_id = sc.cliente_id and restantes > 0 and vence >= current_date
        order by vence asc limit 1 for update;

      if found then
        update public.ventas set restantes = restantes - 1 where id = v.id;
        insert into public.movimientos (cliente_id, venta_id, sesion_id, tipo, cantidad, descripcion, creado_por)
          values (sc.cliente_id, v.id, s.id, 'Consumo', -1, etiqueta, auth.uid());
      else
        insert into public.movimientos (cliente_id, sesion_id, tipo, cantidad, descripcion, sin_paquete, creado_por)
          values (sc.cliente_id, s.id, 'Consumo', -1, etiqueta || ' (sin paquete vigente)', true, auth.uid());
      end if;
      update public.sesion_clientes set consumido = true
        where sesion_id = s.id and cliente_id = sc.cliente_id;

    elsif devolver and sc.consumido then
      select v.* into v from public.movimientos m
        join public.ventas v on v.id = m.venta_id
        where m.sesion_id = s.id and m.cliente_id = sc.cliente_id and m.tipo = 'Consumo'
        order by m.creado_en desc limit 1;

      if found then
        update public.ventas set restantes = least(sesiones, restantes + 1) where id = v.id;
        insert into public.movimientos (cliente_id, venta_id, sesion_id, tipo, cantidad, descripcion, creado_por)
          values (sc.cliente_id, v.id, s.id, 'Devolución', 1, etiqueta, auth.uid());
      end if;
      update public.sesion_clientes set consumido = false
        where sesion_id = s.id and cliente_id = sc.cliente_id;
    end if;
  end loop;

  update public.sesiones set estado = p_estado where id = s.id;

  insert into public.bitacora (quien, nombre, accion)
  values (auth.uid(),
          (select nombre from public.perfiles where id = auth.uid()),
          format('Sesión %s %s → %s', s.fecha, s.hora, p_estado));
end $$;

-- Registra una venta y genera las sesiones con su vigencia.
create or replace function public.vender_paquete(
  p_cliente uuid,
  p_paquete uuid,
  p_monto   numeric default null,
  p_metodo  text default 'Efectivo',
  p_nota    text default null
) returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare pk public.paquetes%rowtype; nueva uuid;
begin
  if not public.es_mostrador() then
    raise exception 'Solo dirección y recepción registran ventas';
  end if;

  select * into pk from public.paquetes where id = p_paquete;
  if not found then raise exception 'Paquete no encontrado'; end if;

  insert into public.ventas (cliente_id, paquete_id, monto, metodo, sesiones, restantes, vence, nota, creado_por)
  values (p_cliente, pk.id, coalesce(p_monto, pk.precio), p_metodo, pk.sesiones, pk.sesiones,
          current_date + pk.vigencia_dias, p_nota, auth.uid())
  returning id into nueva;

  insert into public.movimientos (cliente_id, venta_id, tipo, cantidad, descripcion, creado_por)
  values (p_cliente, nueva, 'Compra', pk.sesiones,
          format('%s · %s sesiones', pk.nombre, pk.sesiones), auth.uid());

  insert into public.bitacora (quien, nombre, accion)
  values (auth.uid(),
          (select nombre from public.perfiles where id = auth.uid()),
          format('Venta registrada: %s', pk.nombre));

  return nueva;
end $$;

-- Saldo disponible por clienta (vigente y sin agendar).
create or replace view public.v_saldo_cliente as
select c.id as cliente_id,
       c.nombre,
       coalesce((select sum(v.restantes) from public.ventas v
                 where v.cliente_id = c.id and v.restantes > 0 and v.vence >= current_date), 0) as disponibles,
       (select count(*) from public.sesion_clientes sc
          join public.sesiones s on s.id = sc.sesion_id
         where sc.cliente_id = c.id and not sc.consumido
           and s.estado in ('reservada','confirmada')
           and (s.fecha + s.hora) >= now())                                                     as agendadas,
       (select min(v.vence) from public.ventas v
         where v.cliente_id = c.id and v.restantes > 0 and v.vence >= current_date)             as vence
from public.clientes c;

-- ------------------------------------------------------------
-- 9 · SEGURIDAD POR FILAS
--     Nadie sin sesión iniciada lee nada. Cada rol ve y escribe
--     solo lo que le corresponde.
-- ------------------------------------------------------------
alter table public.perfiles        enable row level security;
alter table public.espacios        enable row level security;
alter table public.servicios       enable row level security;
alter table public.paquetes        enable row level security;
alter table public.clientes        enable row level security;
alter table public.ventas          enable row level security;
alter table public.movimientos     enable row level security;
alter table public.sesiones        enable row level security;
alter table public.sesion_clientes enable row level security;
alter table public.interesados     enable row level security;
alter table public.lista_espera    enable row level security;
alter table public.ajustes         enable row level security;
alter table public.decisiones      enable row level security;
alter table public.bitacora        enable row level security;

-- Perfiles: cada quien se ve; dirección ve y administra a todos.
drop policy if exists perfiles_propio on public.perfiles;
create policy perfiles_propio on public.perfiles
  for select using (id = auth.uid() or public.es_direccion());
drop policy if exists perfiles_direccion on public.perfiles;
create policy perfiles_direccion on public.perfiles
  for all using (public.es_direccion()) with check (public.es_direccion());

-- Catálogos: todo el equipo los lee; solo dirección los edita.
do $$
declare t text;
begin
  foreach t in array array['espacios','servicios','paquetes','decisiones'] loop
    execute format('drop policy if exists %I_lee on public.%I', t, t);
    execute format('create policy %I_lee on public.%I for select using (public.es_equipo())', t, t);
    execute format('drop policy if exists %I_direccion on public.%I', t, t);
    execute format('create policy %I_direccion on public.%I for all using (public.es_direccion()) with check (public.es_direccion())', t, t);
  end loop;
end $$;

-- Ajustes y política: el equipo los consulta; solo dirección los cambia.
drop policy if exists ajustes_lee on public.ajustes;
create policy ajustes_lee on public.ajustes for select using (public.es_equipo());
drop policy if exists ajustes_direccion on public.ajustes;
create policy ajustes_direccion on public.ajustes
  for all using (public.es_direccion()) with check (public.es_direccion());

-- Clientes: el equipo los consulta; mostrador los registra y edita.
drop policy if exists clientes_lee on public.clientes;
create policy clientes_lee on public.clientes for select using (public.es_equipo());
drop policy if exists clientes_mostrador on public.clientes;
create policy clientes_mostrador on public.clientes
  for all using (public.es_mostrador()) with check (public.es_mostrador());

-- Ventas y movimientos: los ve mostrador (no la instructora).
-- Se escriben por las funciones vender_paquete / registrar_estado_sesion.
drop policy if exists ventas_mostrador on public.ventas;
create policy ventas_mostrador on public.ventas
  for select using (public.es_mostrador());
drop policy if exists ventas_direccion on public.ventas;
create policy ventas_direccion on public.ventas
  for all using (public.es_direccion()) with check (public.es_direccion());

drop policy if exists movimientos_mostrador on public.movimientos;
create policy movimientos_mostrador on public.movimientos
  for select using (public.es_mostrador());

-- Agenda: el equipo la ve; mostrador agenda; la instructora
-- solo modifica las sesiones que imparte.
drop policy if exists sesiones_lee on public.sesiones;
create policy sesiones_lee on public.sesiones for select using (public.es_equipo());
drop policy if exists sesiones_mostrador on public.sesiones;
create policy sesiones_mostrador on public.sesiones
  for all using (public.es_mostrador()) with check (public.es_mostrador());
drop policy if exists sesiones_instructor on public.sesiones;
create policy sesiones_instructor on public.sesiones
  for update using (public.rol_actual() = 'instructor' and instructor_id = auth.uid())
  with check (public.rol_actual() = 'instructor' and instructor_id = auth.uid());

drop policy if exists sesion_clientes_lee on public.sesion_clientes;
create policy sesion_clientes_lee on public.sesion_clientes
  for select using (public.es_equipo());
drop policy if exists sesion_clientes_mostrador on public.sesion_clientes;
create policy sesion_clientes_mostrador on public.sesion_clientes
  for all using (public.es_mostrador()) with check (public.es_mostrador());

-- Interesadas y lista de espera: mostrador.
drop policy if exists interesados_mostrador on public.interesados;
create policy interesados_mostrador on public.interesados
  for all using (public.es_mostrador()) with check (public.es_mostrador());
drop policy if exists espera_equipo on public.lista_espera;
create policy espera_equipo on public.lista_espera
  for select using (public.es_equipo());
drop policy if exists espera_mostrador on public.lista_espera;
create policy espera_mostrador on public.lista_espera
  for all using (public.es_mostrador()) with check (public.es_mostrador());

-- Bitácora: la lee dirección; la escriben las funciones.
drop policy if exists bitacora_direccion on public.bitacora;
create policy bitacora_direccion on public.bitacora
  for select using (public.es_direccion());

-- Permisos de ejecución de las operaciones controladas.
revoke all on function public.registrar_estado_sesion(uuid, text) from public, anon;
revoke all on function public.vender_paquete(uuid, uuid, numeric, text, text) from public, anon;
grant execute on function public.registrar_estado_sesion(uuid, text) to authenticated;
grant execute on function public.vender_paquete(uuid, uuid, numeric, text, text) to authenticated;
