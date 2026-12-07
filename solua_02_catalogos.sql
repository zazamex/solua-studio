-- NOTA: este archivo fue el borrador. El esquema YA ESTA APLICADO en el
-- proyecto Supabase solua-studio, con pequenos ajustes (valores sin acento en
-- los campos de tipo, funciones con search_path fijo y permisos afinados).
-- La version autoritativa son las migraciones guardadas en Supabase.

-- ============================================================
-- SOLÜA Studio · Catálogos iniciales
-- Se ejecuta UNA vez, después de solua_01_esquema.sql
--
-- Carga el espacio, los servicios, los paquetes, la política de
-- asistencia aprobada en My SOLÜA V12 y las decisiones
-- pendientes del Master Brief. NO carga clientes ni sesiones:
-- esos entran ya con información real.
-- ============================================================

-- ------------------------------------------------------------
-- Espacio físico · configuración inicial del Brief §09
-- ------------------------------------------------------------
insert into public.espacios (nombre, tipo, capacidad, activo, nota, orden) values
  ('Gyrotonic 1',           'gyrotonic', 2, true,  'Pulley Tower · máquina 1', 1),
  ('Gyrotonic 2',           'gyrotonic', 2, true,  'Pulley Tower · máquina 2', 2),
  ('Área de piso',          'piso',      6, true,  'Mats, pesas, barra y espejos', 3),
  ('Sala privada wellness', 'wellness',  1, false, 'Sujeta a la distribución del inmueble (Brief §12)', 4)
on conflict do nothing;

-- ------------------------------------------------------------
-- Servicios · precios de referencia, pendientes de definir
-- ------------------------------------------------------------
insert into public.servicios (nombre, duracion_min, capacidad, precio, elemento, tipo_espacio, activo, nota) values
  ('Gyrotonic · Sesión individual',   55, 1, 850, 'agua',   'gyrotonic', true,  null),
  ('Gyrotonic · Sesión dúo',          55, 2, 600, 'agua',   'gyrotonic', true,  'Precio por persona'),
  ('Gyrotonic · Sesión introductoria',55, 1, 450, 'agua',   'gyrotonic', true,  'Primera vez · estrategia de lanzamiento'),
  ('Movilidad y trabajo de piso',     50, 6, 350, 'tierra', 'piso',      true,  null),
  ('Respiración y stretching',        60, 8, 300, 'aire',   'piso',      true,  null),
  ('Entrenamiento complementario',    50, 4, 400, 'fuego',  'piso',      true,  null),
  ('Terapia corporal / masaje',       60, 1, 900, 'aire',   'wellness',  false, 'Depende del espacio privado')
on conflict do nothing;

-- ------------------------------------------------------------
-- Paquetes · mismos nombres que My SOLÜA V12
-- ------------------------------------------------------------
insert into public.paquetes (nombre, sesiones, vigencia_dias, precio, tipo, activo, nota) values
  ('Sesión individual',    1, 30,  850, 'pack',    true, 'Una sesión para conocer Gyrotonic'),
  ('Paquete Esencial',     5, 30, 3900, 'pack',    true, 'Cinco sesiones para dar continuidad'),
  ('Plan mensual',         8, 30, 5800, 'monthly', true, 'Ciclo de 30 días'),
  ('Sesión introductoria', 1, 15,  450, 'pack',    true, 'Apertura · experiencia de prueba')
on conflict do nothing;

-- ------------------------------------------------------------
-- Ajustes del estudio y política de asistencia
-- El texto es el aprobado en My SOLÜA V12: debe decir lo mismo
-- en los dos portales.
-- ------------------------------------------------------------
insert into public.ajustes (
  id, nombre_estudio, descriptor, ciudad,
  abre, cierra, bloque_min, dias_cerrados,
  horas_cancelacion, tolerancia_min, credito_cancel_previa,
  texto_politica, texto_espera, texto_cancel_previa
) values (
  1, 'SOLÜA', 'Movement Studio', 'Monterrey',
  '06:00', '21:00', 60, '{}',
  24, 10, 'devolver',
  'Para que podamos ofrecer tu lugar a otra persona, puedes cancelar o reprogramar con al menos 24 horas de anticipación. Dentro de las últimas 24 horas ya no será posible hacer cambios. Recuerda que, cuando no puedas asistir y ya haya pasado el plazo para realizar cambios, tu sesión contará como una clase utilizada de tu paquete.',
  'Quedarás en la lista para este horario. Si alguien cancela y se libera un espacio, SOLÜA te avisará. No se descontará ningún crédito al registrarte.',
  'El tratamiento del crédito cuando cancelas con 24 horas o más se definirá en las condiciones comerciales de cada paquete.'
) on conflict (id) do nothing;

-- ------------------------------------------------------------
-- Decisiones pendientes · Master Brief §18
-- ------------------------------------------------------------
insert into public.decisiones (texto, hecho, orden) values
  ('Nombre: SOLÜA',                                   true,  1),
  ('Concepto: ciclo + cuatro elementos',              true,  2),
  ('Máquinas iniciales: 2 de Gyrotonic',              true,  3),
  ('Logo (rutas A, B, C en exploración)',             false, 4),
  ('Descriptor: Movement Studio / Wellness Studio',   false, 5),
  ('Paleta definitiva',                               false, 6),
  ('Distribución arquitectónica',                     false, 7),
  ('Espejos, barra y equipamiento',                   false, 8),
  ('Espacio privado wellness (según inmueble)',       false, 9),
  ('Servicios adicionales',                           false, 10),
  ('Investigación de mercado Monterrey',              false, 11),
  ('Estructura de precios',                           false, 12),
  ('Estrategia de lanzamiento y ventas',              false, 13)
on conflict do nothing;

-- ------------------------------------------------------------
-- Último paso, después de que te registres en el portal:
-- convierte tu cuenta en dirección (todas las demás entran
-- como instructora hasta que tú las cambies).
--
--   update public.perfiles
--      set rol = 'direccion', nombre = 'Fernanda'
--    where id = (select id from auth.users where email = 'TU_CORREO');
-- ------------------------------------------------------------
