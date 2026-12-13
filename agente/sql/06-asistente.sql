-- Asistente personal (secretaria) de UNA persona: notas y pendientes, gastos,
-- cumpleaños, agenda de Google Calendar, vigilancia del correo y el resumen
-- de la mañana. Idempotente: editar y reaplicar DESPUÉS de 03 y 04.
--   ssh railway-postgres 'psql -U postgres -d reto -q' < agente/sql/06-asistente.sql
\set ON_ERROR_STOP on
begin;

-- ------------------------------------------------------------ config y tablas

insert into config (clave, valor, descripcion) values
  ('asistente_participante', '"camilo"', 'Slug de la persona que tiene el asistente personal (notas, gastos, agenda, correo)'),
  ('agenda_activa', 'false', 'true cuando la credencial de Google Calendar ya está en n8n'),
  ('agenda_aviso_min', '20', 'Ventana (min) para avisar de un evento del calendario: el tick de 15 min avisa si empieza dentro de este margen'),
  ('correo_desde', to_jsonb(now()), 'Correos con fecha anterior se ignoran (evita procesar la bandeja vieja al activar)'),
  ('correo_ia_dia', '80', 'Máximo de correos al día que pasan por la IA; el resto se avisa sin resumen')
on conflict (clave) do nothing;

create or replace function fn_asistente_id() returns int
language sql stable as $$ select id from participantes where slug = fn_cfg_txt('asistente_participante') $$;

create table if not exists notas (
  id serial primary key,
  participante_id int not null references participantes (id),
  tipo text not null default 'nota' check (tipo in ('nota', 'pendiente')),
  texto text not null,
  proyecto text,
  hecha boolean not null default false,
  creada_en timestamptz not null default now(),
  hecha_en timestamptz
);
create index if not exists notas_idx on notas (participante_id, hecha);

create table if not exists gastos (
  id serial primary key,
  participante_id int not null references participantes (id),
  monto numeric(14, 2) not null check (monto > 0),
  categoria text not null,
  descripcion text,
  fecha date not null default (now() at time zone 'America/Bogota')::date,
  creado_en timestamptz not null default now()
);
create index if not exists gastos_idx on gastos (participante_id, fecha);

create table if not exists cumpleanos (
  id serial primary key,
  participante_id int not null references participantes (id),
  nombre text not null,
  mes int not null check (mes between 1 and 12),
  dia int not null check (dia between 1 and 31)
);
create unique index if not exists cumpleanos_nombre_idx on cumpleanos (participante_id, lower(nombre));

-- Eventos del calendario ya avisados (para no avisar dos veces)
create table if not exists agenda_avisos (
  evento_id text not null,
  inicio timestamptz not null,
  avisado_en timestamptz not null default now(),
  primary key (evento_id, inicio)
);

-- Un registro por correo recibido: deduplica y deja ver qué decidió la IA
create table if not exists correos (
  id serial primary key,
  clave text not null unique,
  de text,
  asunto text,
  recibido_en timestamptz,
  avisado boolean,
  resumen text,
  creado_en timestamptz not null default now()
);

-- ------------------------------------------------------------ utilidades

create or replace function fn_hoy() returns date
language sql stable as $$ select (now() at time zone 'America/Bogota')::date $$;

-- ISO en UTC con Z (lo que pide la API de Google sin líos de '+' en la URL)
create or replace function fn_iso(ts timestamptz) returns text
language sql immutable as $$ select to_char(ts at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"') $$;

-- make_date que no revienta con 29 de febrero o 31 en meses cortos
create or replace function fn_fecha_segura(y int, m int, d int) returns date
language sql immutable as $$
  select make_date(y, m, least(d, extract(day from (make_date(y, m, 1) + interval '1 month - 1 day'))::int))
$$;

create or replace function fn_proximo_cumple(mes int, dia int) returns date
language sql stable as $$
  select case when fn_fecha_segura(extract(year from fn_hoy())::int, mes, dia) >= fn_hoy()
              then fn_fecha_segura(extract(year from fn_hoy())::int, mes, dia)
              else fn_fecha_segura(extract(year from fn_hoy())::int + 1, mes, dia) end
$$;

-- ------------------------------------------------------------ textos

create or replace function fn_texto_notas(pid int, filtro text default null, buscar text default null) returns text
language sql stable as $$
  select coalesce(
    case coalesce(filtro, 'todo') when 'nota' then E'📝 <b>Notas</b>\n' when 'pendiente' then E'☑️ <b>Pendientes</b>\n'
         else E'📝 <b>Notas y pendientes</b>\n' end
    || string_agg(case when n.tipo = 'pendiente' then '☐ ' else '• ' end
         || '#' || n.id || ' ' || fn_html(n.texto)
         || coalesce(' <i>(' || fn_html(n.proyecto) || ')</i>', ''),
         E'\n' order by n.tipo desc, n.id) filter (where n.rn <= 25),
    case when buscar is not null then 'No encontré nada con «' || fn_html(buscar) || '».'
         else 'No tienes nada anotado. Dime «anota que…» o «pendiente: …».' end)
  from (select x.*, row_number() over (order by x.tipo desc, x.id) as rn
          from notas x
         where x.participante_id = pid and not x.hecha
           and (filtro is null or filtro = 'todo' or x.tipo = filtro)
           and (buscar is null or x.texto ilike '%' || buscar || '%' or x.proyecto ilike '%' || buscar || '%')) n
$$;

-- Categorías de gasto: la IA clasifica con estas (ver fn_asistente_herramientas)
create or replace function fn_gasto_categorias() returns jsonb
language sql immutable as $$
  select '["comida","gasolina","transporte","ocio","empresa","hogar","servicios","salud","ropa","deudas","regalos","otros"]'::jsonb
$$;

-- '$  1.250.000' alineado a la derecha en `ancho` caracteres
create or replace function fn_pesos(n numeric, ancho int default 12) returns text
language sql immutable as $$ select '$' || lpad(fn_num(round(coalesce(n, 0))), ancho - 1) $$;

-- Vista del año: tabla mes a mes con barra, reparto por categoría del año y
-- del mes en curso. Bloques <pre> angostos (≤ 30 columnas) para el celular.
create or replace function fn_texto_gastos_anio(pid int, anio int default null) returns text
language plpgsql stable as $$
declare
  a int := coalesce(anio, extract(year from fn_hoy())::int);
  ultimo_mes int := case when a = extract(year from fn_hoy())::int then extract(month from fn_hoy())::int else 12 end;
  total numeric;
  maximo numeric;
  meses text;
  cats text;
  cats_mes text;
  promedio numeric;
  con_gasto int;
  nombres text[] := array['Ene','Feb','Mar','Abr','May','Jun','Jul','Ago','Sep','Oct','Nov','Dic'];
begin
  select sum(monto) into total from gastos where participante_id = pid and extract(year from fecha) = a;
  if total is null then
    return '💸 No tienes gastos anotados en ' || a || E'.\nDime algo como «gasté 30 mil en almuerzo».';
  end if;

  select max(s), count(*) filter (where s > 0), avg(s) filter (where s > 0) into maximo, con_gasto, promedio
    from (select extract(month from fecha) m, sum(monto) s from gastos
           where participante_id = pid and extract(year from fecha) = a group by 1) x;

  select string_agg(nombres[m] || ' ' || case when coalesce(s, 0) = 0 then lpad('—', 12)
           else fn_pesos(s) || ' ' || repeat('█', greatest(1, round(s / maximo * 8)::int)) end,
           E'\n' order by m)
    into meses
    from generate_series(1, ultimo_mes) m
    left join (select extract(month from fecha)::int mm, sum(monto) s from gastos
                where participante_id = pid and extract(year from fecha) = a group by 1) x on x.mm = m;

  select string_agg(rpad(initcap(categoria), 11) || fn_pesos(s) || lpad(round(s / total * 100)::text || '%', 5),
                    E'\n' order by s desc)
    into cats
    from (select categoria, sum(monto) s from gastos
           where participante_id = pid and extract(year from fecha) = a group by 1) x;

  if a = extract(year from fn_hoy())::int then
    select string_agg(rpad(initcap(categoria), 11) || fn_pesos(s), E'\n' order by s desc)
      into cats_mes
      from (select categoria, sum(monto) s from gastos
             where participante_id = pid and fecha >= date_trunc('month', fn_hoy())::date group by 1) x;
  end if;

  return '💸 <b>Gastos ' || a || '</b> · total <b>$' || fn_num(round(total)) || E'</b>\n'
      || '<i>Promedio por mes con gastos: $' || fn_num(round(promedio)) || E'</i>\n\n'
      || E'📅 <b>Mes a mes</b>\n<pre>' || fn_html(meses) || E'</pre>\n'
      || E'📊 <b>En qué se va (año)</b>\n<pre>' || fn_html(cats) || '</pre>'
      || coalesce(E'\n🗓 <b>' || (array['Enero','Febrero','Marzo','Abril','Mayo','Junio','Julio','Agosto','Septiembre','Octubre','Noviembre','Diciembre'])[extract(month from fn_hoy())::int]
           || E'</b>\n<pre>' || fn_html(cats_mes) || '</pre>', '');
end $$;

create or replace function fn_texto_gastos(pid int, periodo text) returns text
language plpgsql stable as $$
declare
  desde date;
  hasta date := fn_hoy();
  etiqueta text;
  total numeric;
  por_cat text;
  ultimos text;
begin
  if coalesce(periodo, 'año') in ('año', 'anio') then return fn_texto_gastos_anio(pid); end if;
  case periodo
    when 'hoy' then desde := fn_hoy(); etiqueta := 'hoy';
    when 'semana' then desde := fn_hoy() - 6; etiqueta := 'últimos 7 días';
    when 'mes_pasado' then desde := (date_trunc('month', fn_hoy()) - interval '1 month')::date;
                           hasta := (date_trunc('month', fn_hoy()) - interval '1 day')::date; etiqueta := 'mes pasado';
    else desde := date_trunc('month', fn_hoy())::date; etiqueta := 'este mes';
  end case;

  select sum(monto) into total from gastos where participante_id = pid and fecha between desde and hasta;
  if total is null then return '💸 No tienes gastos anotados ' || etiqueta || '.'; end if;

  select string_agg('• ' || categoria || ': $' || fn_num(s) || ' <i>(' || n || ')</i>', E'\n' order by s desc)
    into por_cat
    from (select categoria, sum(monto) s, count(*) n from gastos
           where participante_id = pid and fecha between desde and hasta group by categoria) x;

  select string_agg('#' || id || ' · ' || fn_dia_corto(fecha) || ' — $' || fn_num(monto) || ' ' || categoria
                      || coalesce(' · ' || fn_html(descripcion), ''),
                    E'\n' order by fecha desc, id desc)
    into ultimos
    from (select * from gastos where participante_id = pid and fecha between desde and hasta
           order by fecha desc, id desc limit 5) x;

  return '💸 <b>Gastos · ' || etiqueta || E'</b>\nTotal: <b>$' || fn_num(total) || E'</b>\n\n'
      || por_cat || E'\n\n<i>Últimos</i>\n' || ultimos;
end $$;

create or replace function fn_texto_cumpleanos(pid int, buscar text default null) returns text
language sql stable as $$
  select coalesce(
    case when buscar is null then E'🎂 <b>Próximos cumpleaños</b>\n' else '' end
    || string_agg('• ' || fn_html(c.nombre) || ' — ' || c.dia || ' de '
         || (array['enero','febrero','marzo','abril','mayo','junio','julio','agosto','septiembre','octubre','noviembre','diciembre'])[c.mes]
         || case when c.prox = fn_hoy() then ' · <b>¡hoy!</b>'
                 when c.prox = fn_hoy() + 1 then ' · mañana'
                 else ' · en ' || (c.prox - fn_hoy()) || ' días' end,
         E'\n' order by c.prox),
    case when buscar is not null then 'No tengo guardado el cumpleaños de ' || fn_html(buscar) || '.'
         else 'No hay cumpleaños en los próximos 30 días.' end)
  from (select x.*, fn_proximo_cumple(x.mes, x.dia) as prox from cumpleanos x
         where x.participante_id = pid
           and (buscar is null or x.nombre ilike '%' || buscar || '%')) c
  where buscar is not null or c.prox <= fn_hoy() + 30
$$;

-- Hoy, mañana y dentro de una semana (para alcanzar a comprar algo)
create or replace function fn_cumpleanos_cercanos(pid int) returns text
language sql stable as $$
  select string_agg(
           case when fn_proximo_cumple(mes, dia) = fn_hoy() then '🎂 Hoy cumple <b>' || fn_html(nombre) || '</b>'
                when fn_proximo_cumple(mes, dia) = fn_hoy() + 1 then '🎂 Mañana cumple ' || fn_html(nombre)
                else '🎁 En una semana cumple ' || fn_html(nombre) end,
           E'\n' order by fn_proximo_cumple(mes, dia), nombre)
    from cumpleanos
   where participante_id = pid
     and fn_proximo_cumple(mes, dia) in (fn_hoy(), fn_hoy() + 1, fn_hoy() + 7)
$$;

-- ------------------------------------------------------------ agenda (Google Calendar)

create or replace function fn_evento_inicio(ev jsonb) returns timestamptz
language sql stable as $$
  select coalesce((ev -> 'start' ->> 'dateTime')::timestamptz,
                  ((ev -> 'start' ->> 'date')::timestamp) at time zone 'America/Bogota')
$$;

-- '3:00 pm — Reunión con X · 📍 Oficina'  (o 'todo el día — …')
create or replace function fn_evento_linea(ev jsonb) returns text
language sql stable as $$
  select case when ev -> 'start' ? 'dateTime'
              then to_char((ev -> 'start' ->> 'dateTime')::timestamptz at time zone 'America/Bogota', 'FMHH12:MI')
                   || case when extract(hour from (ev -> 'start' ->> 'dateTime')::timestamptz at time zone 'America/Bogota') < 12
                           then ' am' else ' pm' end
              else 'todo el día' end
      || ' — ' || fn_html(coalesce(nullif(ev ->> 'summary', ''), '(sin título)'))
      || coalesce(' · 📍 ' || fn_html(nullif(ev ->> 'location', '')), '')
$$;

-- Lista agrupada por día
create or replace function fn_texto_agenda(items jsonb) returns text
language sql stable as $$
  select coalesce(string_agg(linea, E'\n' order by orden), 'Nada en el calendario.')
    from (select fn_evento_inicio(ev) as orden,
                 case when lag((fn_evento_inicio(ev) at time zone 'America/Bogota')::date)
                             over (order by fn_evento_inicio(ev)) is distinct from (fn_evento_inicio(ev) at time zone 'America/Bogota')::date
                      then E'\n<b>' || fn_dia_corto((fn_evento_inicio(ev) at time zone 'America/Bogota')::date) || E'</b>\n'
                      else '' end || '• ' || fn_evento_linea(ev) as linea
            from jsonb_array_elements(coalesce(items, '[]')) ev
           where coalesce(ev ->> 'status', '') <> 'cancelled') x
$$;

-- Resumen de las 7 am del asistente. `agenda`: 'ok' (items válidos), 'error' u 'off'.
create or replace function fn_resumen_manana(pid int, items jsonb, agenda text, tareas jsonb) returns text
language plpgsql stable as $$
declare
  p participantes;
  t text;
  partes text[] := '{}';
  x text;
  n int;
begin
  select * into p from participantes where id = pid;
  t := '☀️ <b>Buenos días, ' || fn_html(fn_nombre(p)) || '</b> · ' || fn_dia_corto(fn_hoy());

  if agenda = 'ok' then
    partes := partes || (E'📅 <b>Hoy</b>\n' || trim(leading E'\n' from
      regexp_replace(fn_texto_agenda(items), E'^\\n<b>[^<]*</b>\\n', '')));
  elsif agenda = 'error' then
    partes := partes || '📅 ⚠️ No pude leer tu calendario.'::text;
  end if;

  x := fn_cumpleanos_cercanos(pid);
  if x is not null then partes := partes || x; end if;

  select string_agg('• ' || to_char(vence_en at time zone 'America/Bogota', 'FMHH12:MI')
           || case when extract(hour from vence_en at time zone 'America/Bogota') < 12 then ' am' else ' pm' end
           || ' — ' || fn_html(texto), E'\n' order by vence_en)
    into x
    from recordatorios
   where para = pid and estado = 'PENDIENTE' and (vence_en at time zone 'America/Bogota')::date = fn_hoy();
  if x is not null then partes := partes || (E'⏰ <b>Recordatorios de hoy</b>\n' || x); end if;

  select count(*), string_agg('☐ ' || fn_html(texto), E'\n' order by id) filter (where rn <= 3)
    into n, x
    from (select *, row_number() over (order by id) rn from notas
           where participante_id = pid and tipo = 'pendiente' and not hecha) q;
  if n > 0 then
    partes := partes || ('📝 <b>Pendientes</b> (' || n || E')\n' || x
      || case when n > 3 then E'\n<i>…y ' || (n - 3) || ' más</i>' else '' end);
  end if;

  if extract(day from fn_hoy()) = 1 and exists (select 1 from gastos where participante_id = pid
       and fecha >= (date_trunc('month', fn_hoy()) - interval '1 month')::date and fecha < fn_hoy()) then
    partes := partes || fn_texto_gastos(pid, 'mes_pasado');
  end if;

  if tareas is not null and jsonb_array_length(coalesce(tareas -> 'asignadas', '[]')) + jsonb_array_length(coalesce(tareas -> 'porVotar', '[]'))
       + jsonb_array_length(coalesce(tareas -> 'porAprobar', '[]')) > 0 then
    partes := partes || fn_texto_tareas_xenith(tareas);
  end if;

  if cardinality(partes) = 0 then
    return t || E'\n\nDía despejado: nada en la agenda ni pendientes. Aprovéchelo.';
  end if;
  return t || E'\n\n' || array_to_string(partes, E'\n\n');
end $$;

-- Vuelve del workflow "Reto · Agenda" con la respuesta de Google (o su error).
-- `params.accion`: ver | crear | proximos | resumen.
create or replace function fn_agenda_respuesta(params jsonb, resp jsonb) returns jsonb
language plpgsql as $$
declare
  accion text := params ->> 'accion';
  chat bigint := (params ->> 'chat_id')::bigint;
  pid int := (params ->> 'participante_id')::int;
  ok boolean := resp ? 'items';
  acts jsonb := '[]'::jsonb;
  ev jsonb;
  ini timestamptz;
begin
  if accion = 'crear' then
    if resp ? 'id' and resp ? 'start' then
      return jsonb_build_array(fn_send(chat, '📅 Agendado: <b>' || fn_html(coalesce(resp ->> 'summary', '')) || '</b> · '
        || case when resp -> 'start' ? 'dateTime' then fn_fecha_corta((resp -> 'start' ->> 'dateTime')::timestamptz)
                else fn_dia_corto((resp -> 'start' ->> 'date')::date) || ', todo el día' end));
    end if;
    return jsonb_build_array(fn_send(chat, '⚠️ No pude crear el evento en tu calendario'
      || case when fn_cfg_txt('agenda_activa') <> 'true' then ' (todavía no está conectado).' else '. Intenta en un rato.' end));
  end if;

  if accion = 'ver' then
    if not ok then
      return jsonb_build_array(fn_send(chat, '⚠️ No pude leer tu calendario'
        || case when fn_cfg_txt('agenda_activa') <> 'true' then ' (todavía no está conectado).' else '. Intenta en un rato.' end));
    end if;
    return jsonb_build_array(fn_send(chat, '📅 <b>' || fn_html(coalesce(params ->> 'titulo', 'Tu agenda')) || '</b>'
      || case when jsonb_array_length(resp -> 'items') = 0 then E'\nNada en el calendario.' else E'\n' || fn_texto_agenda(resp -> 'items') end));
  end if;

  if accion = 'proximos' then
    if not ok then return acts; end if;
    for ev in select x from jsonb_array_elements(resp -> 'items') x
               where x -> 'start' ? 'dateTime' and coalesce(x ->> 'status', '') <> 'cancelled'
    loop
      ini := (ev -> 'start' ->> 'dateTime')::timestamptz;
      continue when ini <= now() or ini > now() + make_interval(mins => fn_cfg_txt('agenda_aviso_min')::int);
      insert into agenda_avisos (evento_id, inicio) values (ev ->> 'id', ini) on conflict do nothing;
      continue when not found;
      acts := acts || fn_send(chat, '📅 <b>En ' || greatest(1, round(extract(epoch from ini - now()) / 60)) || ' min</b> · '
        || fn_evento_linea(ev) || coalesce(E'\n🔗 ' || fn_html(ev ->> 'hangoutLink'), ''));
    end loop;
    delete from agenda_avisos where inicio < now() - interval '2 days';
    return acts;
  end if;

  if accion = 'resumen' then
    return jsonb_build_array(fn_send(chat, fn_resumen_manana(pid,
      case when ok then resp -> 'items' end,
      case when ok then 'ok' when fn_cfg_txt('agenda_activa') = 'true' then 'error' else 'off' end,
      params -> 'tareas')));
  end if;
  return acts;
end $$;

-- ------------------------------------------------------------ herramientas del agente

create or replace function fn_asistente_prompt() returns text
language sql stable as $$
  select E'\n' || 'ADEMÁS eres su SECRETARIA PERSONAL (solo de él). Puedes:' || E'\n'
    || '- Anotar ideas (tipo nota) y pendientes sin hora (tipo pendiente), listarlos y cerrarlos por #id.' || E'\n'
    || '- Registrar gastos en pesos colombianos ("gasté 30 mil en almuerzo" = 30000, comida; "tanqueé" = gasolina; '
    || 'lo de Xenith = empresa), corregirlos o borrarlos por #id, y mostrar en qué se le va la plata. '
    || 'Si solo dice "gastos", usa ver_gastos con periodo "año".' || E'\n'
    || '- Guardar y consultar cumpleaños.' || E'\n'
    || '- Ver su agenda de Google Calendar y crear eventos ("agéndame", "pon en el calendario"). '
    || 'Un recordatorio es un aviso del bot; un evento va a su calendario: si dice "agenda" o "reunión", es evento.' || E'\n'
    || '- Recordatorios que se repiten (repetir: diario, laborables, semanal, mensual, anual). '
    || '"Todos los lunes y jueves" son dos recordatorios semanales: crea uno y dile que te pida el otro.' || E'\n'
    || '- Para "¿qué tengo mañana/esta semana?" usa ver_agenda con el rango de fechas.'
$$;

create or replace function fn_asistente_herramientas() returns jsonb
language sql stable as $$
  select jsonb_build_array(
    jsonb_build_object('name', 'anotar',
      'description', 'Guarda una nota (idea, dato) o un pendiente sin hora (algo por hacer).',
      'input_schema', jsonb_build_object('type', 'object', 'additionalProperties', false,
        'required', jsonb_build_array('texto', 'tipo'),
        'properties', jsonb_build_object(
          'texto', jsonb_build_object('type', 'string'),
          'tipo', jsonb_build_object('type', 'string', 'enum', jsonb_build_array('nota', 'pendiente')),
          'proyecto', jsonb_build_object('type', 'string', 'description', 'Proyecto o tema, si lo menciona (oaxis, Vector, casa…).')))),
    jsonb_build_object('name', 'ver_notas',
      'description', 'Lista sus notas y pendientes abiertos, con #id. Puede filtrar por tipo o buscar una palabra.',
      'input_schema', jsonb_build_object('type', 'object', 'additionalProperties', false,
        'properties', jsonb_build_object(
          'tipo', jsonb_build_object('type', 'string', 'enum', jsonb_build_array('nota', 'pendiente', 'todo')),
          'buscar', jsonb_build_object('type', 'string')))),
    jsonb_build_object('name', 'cerrar_nota',
      'description', 'Marca un pendiente como hecho o archiva una nota, por su #id.',
      'input_schema', jsonb_build_object('type', 'object', 'additionalProperties', false,
        'required', jsonb_build_array('id'),
        'properties', jsonb_build_object('id', jsonb_build_object('type', 'integer')))),
    jsonb_build_object('name', 'registrar_gasto',
      'description', 'Anota un gasto en pesos colombianos.',
      'input_schema', jsonb_build_object('type', 'object', 'additionalProperties', false,
        'required', jsonb_build_array('monto', 'categoria'),
        'properties', jsonb_build_object(
          'monto', jsonb_build_object('type', 'number', 'description', 'En COP, sin puntos: "30 mil" = 30000, "1,2 millones" = 1200000.'),
          'categoria', jsonb_build_object('type', 'string', 'enum', fn_gasto_categorias(),
            'description', 'comida: mercado, restaurantes, domicilios, café. gasolina: combustible del carro o la moto. '
              || 'transporte: Uber, taxi, bus, peajes, parqueadero. ocio: salidas, rumba, cine, viajes, juegos, suscripciones de entretenimiento. '
              || 'empresa: gastos de Xenith (software, dominios, hosting, publicidad, herramientas, reuniones de trabajo). '
              || 'hogar: arriendo, aseo, cosas de la casa. servicios: luz, agua, gas, internet, celular. '
              || 'deudas: cuotas, tarjeta de crédito, préstamos.'),
          'descripcion', jsonb_build_object('type', 'string'),
          'fecha', jsonb_build_object('type', 'string', 'description', 'YYYY-MM-DD; se omite si fue hoy.')))),
    jsonb_build_object('name', 'ver_gastos',
      'description', 'Cuánto ha gastado. Si solo dice "gastos" o pregunta por el año, usa periodo "año": '
        || 'tabla mes a mes y en qué se le va la plata. Los demás periodos muestran el detalle con #id.',
      'input_schema', jsonb_build_object('type', 'object', 'additionalProperties', false,
        'properties', jsonb_build_object(
          'periodo', jsonb_build_object('type', 'string', 'enum', jsonb_build_array('año', 'hoy', 'semana', 'mes', 'mes_pasado'))))),
    jsonb_build_object('name', 'corregir_gasto',
      'description', 'Corrige el monto o la categoría de un gasto por su #id, o lo borra.',
      'input_schema', jsonb_build_object('type', 'object', 'additionalProperties', false,
        'required', jsonb_build_array('id'),
        'properties', jsonb_build_object(
          'id', jsonb_build_object('type', 'integer'),
          'monto', jsonb_build_object('type', 'number'),
          'categoria', jsonb_build_object('type', 'string', 'enum', fn_gasto_categorias()),
          'borrar', jsonb_build_object('type', 'boolean')))),
    jsonb_build_object('name', 'guardar_cumpleanos',
      'description', 'Guarda (o corrige) el cumpleaños de alguien. El bot lo avisa cada año.',
      'input_schema', jsonb_build_object('type', 'object', 'additionalProperties', false,
        'required', jsonb_build_array('nombre', 'mes', 'dia'),
        'properties', jsonb_build_object(
          'nombre', jsonb_build_object('type', 'string'),
          'mes', jsonb_build_object('type', 'integer', 'minimum', 1, 'maximum', 12),
          'dia', jsonb_build_object('type', 'integer', 'minimum', 1, 'maximum', 31)))),
    jsonb_build_object('name', 'ver_cumpleanos',
      'description', 'Próximos cumpleaños (30 días) o el de una persona.',
      'input_schema', jsonb_build_object('type', 'object', 'additionalProperties', false,
        'properties', jsonb_build_object('nombre', jsonb_build_object('type', 'string')))),
    jsonb_build_object('name', 'ver_agenda',
      'description', 'Eventos de su Google Calendar entre dos fechas (inclusive).',
      'input_schema', jsonb_build_object('type', 'object', 'additionalProperties', false,
        'required', jsonb_build_array('desde', 'hasta'),
        'properties', jsonb_build_object(
          'desde', jsonb_build_object('type', 'string', 'description', 'YYYY-MM-DD'),
          'hasta', jsonb_build_object('type', 'string', 'description', 'YYYY-MM-DD')))),
    jsonb_build_object('name', 'crear_evento',
      'description', 'Crea un evento en su Google Calendar.',
      'input_schema', jsonb_build_object('type', 'object', 'additionalProperties', false,
        'required', jsonb_build_array('titulo', 'inicio'),
        'properties', jsonb_build_object(
          'titulo', jsonb_build_object('type', 'string'),
          'inicio', jsonb_build_object('type', 'string', 'description', 'YYYY-MM-DD HH:MM (Bogotá), o solo YYYY-MM-DD si es todo el día.'),
          'duracion_min', jsonb_build_object('type', 'integer', 'description', 'Por defecto 60.'),
          'lugar', jsonb_build_object('type', 'string')))))
$$;

-- Ejecuta una herramienta del asistente. Devuelve {respuesta, acts, memoria}.
create or replace function fn_asistente_herramienta(yo participantes, herr text, inp jsonb, chat bigint) returns jsonb
language plpgsql as $$
declare
  n notas;
  g gastos;
  c cumpleanos;
  d1 date;
  d2 date;
  ini timestamptz;
  dur int;
  ev jsonb;
  mes_total numeric;
begin
  if herr = 'anotar' then
    insert into notas (participante_id, tipo, texto, proyecto)
    values (yo.id, coalesce(inp ->> 'tipo', 'nota'), left(trim(inp ->> 'texto'), 500), nullif(trim(inp ->> 'proyecto'), ''))
    returning * into n;
    return jsonb_build_object('respuesta',
      case when n.tipo = 'pendiente' then '☑️ Pendiente anotado (#' else '📝 Nota guardada (#' end || n.id || '): ' || fn_html(n.texto));

  elsif herr = 'ver_notas' then
    return jsonb_build_object('respuesta', fn_texto_notas(yo.id, inp ->> 'tipo', nullif(trim(inp ->> 'buscar'), '')),
                              'memoria', '(le mostré sus notas)');

  elsif herr = 'cerrar_nota' then
    update notas set hecha = true, hecha_en = now()
     where id = (inp ->> 'id')::int and participante_id = yo.id and not hecha
    returning * into n;
    return jsonb_build_object('respuesta', case when n.id is null then 'No encontré esa nota entre las abiertas.'
      else '✅ <s>' || fn_html(n.texto) || '</s>' end);

  elsif herr = 'registrar_gasto' then
    if coalesce((inp ->> 'monto')::numeric, 0) <= 0 or (inp ->> 'monto')::numeric >= 1000000000 then
      return jsonb_build_object('respuesta', '¿Cuánto fue? No me cuadró la cifra.');
    end if;
    begin
      d1 := coalesce(nullif(inp ->> 'fecha', '')::date, fn_hoy());
    exception when others then d1 := fn_hoy();
    end;
    insert into gastos (participante_id, monto, categoria, descripcion, fecha)
    values (yo.id, round((inp ->> 'monto')::numeric),
            case when fn_gasto_categorias() ? (inp ->> 'categoria') then inp ->> 'categoria' else 'otros' end,
            nullif(left(trim(inp ->> 'descripcion'), 200), ''), least(d1, fn_hoy()))
    returning * into g;
    select sum(monto) into mes_total from gastos
     where participante_id = yo.id and fecha >= date_trunc('month', fn_hoy())::date;
    return jsonb_build_object('respuesta', '💸 Anotado (#' || g.id || '): $' || fn_num(g.monto) || ' en ' || g.categoria
      || coalesce(' (' || fn_html(g.descripcion) || ')', '')
      || case when g.fecha <> fn_hoy() then ' el ' || fn_dia_corto(g.fecha) else '' end
      || '. Este mes vas en $' || fn_num(coalesce(mes_total, 0)) || '.');

  elsif herr = 'corregir_gasto' then
    if coalesce((inp ->> 'borrar')::boolean, false) then
      delete from gastos where id = (inp ->> 'id')::int and participante_id = yo.id returning * into g;
      return jsonb_build_object('respuesta', case when g.id is null then 'No encontré ese gasto.'
        else '🗑 Borrado: $' || fn_num(g.monto) || ' en ' || g.categoria || coalesce(' (' || fn_html(g.descripcion) || ')', '') || '.' end);
    end if;
    if (inp ->> 'monto') is not null and ((inp ->> 'monto')::numeric <= 0 or (inp ->> 'monto')::numeric >= 1000000000) then
      return jsonb_build_object('respuesta', 'Ese monto no me cuadra.');
    end if;
    update gastos
       set monto = coalesce(round((inp ->> 'monto')::numeric), monto),
           categoria = case when fn_gasto_categorias() ? (inp ->> 'categoria') then inp ->> 'categoria' else categoria end
     where id = (inp ->> 'id')::int and participante_id = yo.id
    returning * into g;
    return jsonb_build_object('respuesta', case when g.id is null then 'No encontré ese gasto.'
      else '✏️ Gasto #' || g.id || ': $' || fn_num(g.monto) || ' en ' || g.categoria || '.' end);

  elsif herr = 'ver_gastos' then
    return jsonb_build_object('respuesta', fn_texto_gastos(yo.id, inp ->> 'periodo'), 'memoria', '(le mostré sus gastos)');

  elsif herr = 'guardar_cumpleanos' then
    begin
      perform make_date(2024, (inp ->> 'mes')::int, (inp ->> 'dia')::int);
    exception when others then
      return jsonb_build_object('respuesta', 'Esa fecha no existe. ¿Qué día es?');
    end;
    insert into cumpleanos (participante_id, nombre, mes, dia)
    values (yo.id, left(trim(inp ->> 'nombre'), 80), (inp ->> 'mes')::int, (inp ->> 'dia')::int)
    on conflict (participante_id, lower(nombre)) do update set mes = excluded.mes, dia = excluded.dia
    returning * into c;
    return jsonb_build_object('respuesta', '🎂 Guardado: ' || fn_html(c.nombre) || ', ' || c.dia || ' de '
      || (array['enero','febrero','marzo','abril','mayo','junio','julio','agosto','septiembre','octubre','noviembre','diciembre'])[c.mes]
      || '. Te aviso una semana antes, el día anterior y el mismo día.');

  elsif herr = 'ver_cumpleanos' then
    return jsonb_build_object('respuesta', fn_texto_cumpleanos(yo.id, nullif(trim(inp ->> 'nombre'), '')),
                              'memoria', '(le mostré cumpleaños)');

  elsif herr = 'ver_agenda' then
    begin
      d1 := (inp ->> 'desde')::date;
      d2 := greatest(coalesce((inp ->> 'hasta')::date, d1), d1);
    exception when others then
      return jsonb_build_object('respuesta', 'No entendí las fechas. ¿De qué día a qué día?');
    end;
    d2 := least(d2, d1 + 31);
    return jsonb_build_object(
      'acts', jsonb_build_array(fn_accion('__agenda', jsonb_build_object(
        'accion', 'ver', 'chat_id', chat, 'participante_id', yo.id,
        'timeMin', fn_iso(d1::timestamp at time zone 'America/Bogota'),
        'timeMax', fn_iso((d2 + 1)::timestamp at time zone 'America/Bogota'),
        'titulo', case when d1 = d2 and d1 = fn_hoy() then 'Hoy'
                       when d1 = d2 and d1 = fn_hoy() + 1 then 'Mañana'
                       when d1 = d2 then fn_dia_corto(d1)
                       else fn_dia_corto(d1) || ' a ' || fn_dia_corto(d2) end))),
      'memoria', '(le mostré su agenda)');

  elsif herr = 'crear_evento' then
    dur := greatest(5, least(coalesce((inp ->> 'duracion_min')::int, 60), 1440));
    if (inp ->> 'inicio') ~ '^\d{4}-\d{2}-\d{2}$' then
      begin d1 := (inp ->> 'inicio')::date;
      exception when others then return jsonb_build_object('respuesta', 'No entendí la fecha del evento.');
      end;
      ev := jsonb_build_object('summary', left(trim(inp ->> 'titulo'), 200),
        'start', jsonb_build_object('date', d1::text), 'end', jsonb_build_object('date', (d1 + 1)::text));
    else
      ini := fn_parse_fecha_local(inp ->> 'inicio');
      if ini is null then return jsonb_build_object('respuesta', 'No entendí la hora del evento. ¿Cuándo es?'); end if;
      if ini < now() - interval '1 hour' then return jsonb_build_object('respuesta', 'Esa hora ya pasó. ¿Para cuándo lo agendo?'); end if;
      ev := jsonb_build_object('summary', left(trim(inp ->> 'titulo'), 200),
        'start', jsonb_build_object('dateTime', to_char(ini at time zone 'America/Bogota', 'YYYY-MM-DD"T"HH24:MI:SS'), 'timeZone', 'America/Bogota'),
        'end', jsonb_build_object('dateTime', to_char((ini + make_interval(mins => dur)) at time zone 'America/Bogota', 'YYYY-MM-DD"T"HH24:MI:SS'), 'timeZone', 'America/Bogota'));
    end if;
    if nullif(trim(inp ->> 'lugar'), '') is not null then ev := ev || jsonb_build_object('location', trim(inp ->> 'lugar')); end if;
    return jsonb_build_object(
      'acts', jsonb_build_array(fn_accion('__agenda', jsonb_build_object(
        'accion', 'crear', 'crear', true, 'chat_id', chat, 'participante_id', yo.id, 'evento', ev))),
      'memoria', '(creé el evento «' || (ev ->> 'summary') || '» en su calendario)');
  end if;
  return jsonb_build_object('respuesta', '🤔 No te entendí.');
end $$;

-- ------------------------------------------------------------ correo empresarial

-- Llega del workflow "Reto · Correo" (IMAP, formato simple, textos recortados).
-- Deduplica y lo manda a clasificar a la IA (modo 'correo' del agente).
create or replace function fn_correo_entrante(m jsonb) returns jsonb
language plpgsql as $$
declare
  p participantes;
  de text := left(coalesce(m ->> 'from', '?'), 200);
  asunto text := left(coalesce(nullif(trim(m ->> 'subject'), ''), '(sin asunto)'), 300);
  fecha timestamptz;
  cuerpo text;
  cid int;
  masivo boolean := m -> 'metadata' ? 'list-unsubscribe' or de ~* '(mailer-daemon|postmaster)@';
begin
  select * into p from participantes where id = fn_asistente_id();
  if p.telegram_user_id is null then return '[]'::jsonb; end if;

  begin fecha := (m ->> 'date')::timestamptz;
  exception when others then fecha := now();
  end;
  -- Al activar el trigger, IMAP entrega también lo de hoy: lo anterior a la
  -- activación ya lo vio él.
  if coalesce(fecha, now()) < fn_cfg_txt('correo_desde')::timestamptz - interval '5 minutes' then return '[]'::jsonb; end if;

  insert into correos (clave, de, asunto, recibido_en)
  values (coalesce(m -> 'metadata' ->> 'message-id', md5(de || asunto || coalesce(m ->> 'date', ''))), de, asunto, fecha)
  on conflict (clave) do nothing
  returning id into cid;
  if cid is null then return '[]'::jsonb; end if;

  -- Boletines y rebotes: ni se consultan a la IA ni se avisan.
  if masivo then
    update correos set avisado = false, resumen = '(masivo)' where id = cid;
    return '[]'::jsonb;
  end if;

  cuerpo := coalesce(nullif(trim(m ->> 'textPlain'), ''),
                     regexp_replace(regexp_replace(coalesce(m ->> 'textHtml', ''),
                       '<style[^>]*>.*?</style>|<script[^>]*>.*?</script>|<[^>]+>', ' ', 'gi'), '(&nbsp;|\s)+', ' ', 'g'));
  cuerpo := left(trim(cuerpo), 1500);

  return jsonb_build_array(fn_accion('__agente', jsonb_build_object(
    'modo', 'correo', 'chat_id', p.telegram_user_id, 'participante_id', p.id, 'correo_id', cid,
    'texto', 'De: ' || de || E'\nAsunto: ' || asunto || E'\n\n' || cuerpo)));
end $$;

-- Ojo: $2/$3 posicionales; con nombre, `resumen` se confundiría con la columna.
create or replace function fn_correo_aviso(cid int, resumen text, urgente boolean) returns text
language sql stable as $$
  select case when $3 then '🔴 ' else '' end || '📧 <b>'
      || fn_html(coalesce(nullif(trim(both ' "' from split_part(c.de, '<', 1)), ''), c.de)) || E'</b>\n<i>'
      || fn_html(c.asunto) || '</i>' || coalesce(E'\n' || fn_html($2), '')
    from correos c where c.id = cid
$$;

-- Arma la llamada a la IA para clasificar un correo (o avisa sin IA si se topó).
create or replace function fn_correo_preparar(p jsonb, yo participantes) returns jsonb
language plpgsql stable as $$
declare
  chat bigint := (p ->> 'chat_id')::bigint;
  cid int := (p ->> 'correo_id')::int;
  mes_usd numeric;
  hoy_n int;
begin
  select coalesce(sum(costo_usd), 0) into mes_usd from uso_ia
   where date_trunc('month', creado_en at time zone 'America/Bogota') = date_trunc('month', now() at time zone 'America/Bogota');
  select count(*) into hoy_n from uso_ia
   where herramienta = '__correo' and (creado_en at time zone 'America/Bogota')::date = fn_hoy();
  if mes_usd >= fn_cfg_txt('ia_tope_mes_usd')::numeric or hoy_n >= fn_cfg_txt('correo_ia_dia')::int then
    return jsonb_build_object('ok', false, 'acts', jsonb_build_array(fn_send(chat, fn_correo_aviso(cid, null, false))));
  end if;

  return jsonb_build_object('ok', true,
    'ctx', jsonb_build_object('modo', 'correo', 'participante_id', yo.id, 'chat_id', chat, 'correo_id', cid),
    'body', jsonb_build_object(
      'model', fn_cfg_txt('ia_modelo'),
      'max_tokens', 200,
      'system', 'Filtras el correo empresarial de ' || yo.nombre || ' (' || coalesce(yo.xenith_email, 'Xenith') || '), '
        || 'cofundador de Xenith, empresa colombiana de software y tecnología (líneas: oaxis, GA-IA, EDGE, Vector). '
        || 'Decide si vale la pena avisarle por Telegram AHORA.' || E'\n'
        || 'SÍ avisa: clientes o posibles clientes, cotizaciones, propuestas, socios y proveedores, pagos y facturas '
        || 'que debe atender, bancos (movimientos, alertas de seguridad), DIAN, cámara de comercio y gobierno, '
        || 'citas y reuniones, cualquier persona que pida respuesta o acción, accesos o cambios de cuenta que él no pidió.' || E'\n'
        || 'NO avises: publicidad, boletines, promociones, redes sociales, notificaciones automáticas de rutina, '
        || 'confirmaciones que no piden nada.' || E'\n'
        || 'urgente = solo si hay plata, un plazo de hoy/mañana o un riesgo de seguridad.' || E'\n'
        || 'resumen: una frase de máximo 20 palabras, en español neutro, con qué quieren y qué tendría que hacer.',
      'tools', jsonb_build_array(jsonb_build_object('name', 'clasificar',
        'description', 'Decisión sobre el correo.',
        'input_schema', jsonb_build_object('type', 'object', 'additionalProperties', false,
          'required', jsonb_build_array('avisar', 'urgente', 'resumen'),
          'properties', jsonb_build_object(
            'avisar', jsonb_build_object('type', 'boolean'),
            'urgente', jsonb_build_object('type', 'boolean'),
            'resumen', jsonb_build_object('type', 'string'))))),
      'tool_choice', jsonb_build_object('type', 'tool', 'name', 'clasificar'),
      'messages', jsonb_build_array(jsonb_build_object('role', 'user', 'content', p ->> 'texto'))));
end $$;

create or replace function fn_correo_clasificado(ctx jsonb, resp jsonb) returns jsonb
language plpgsql as $$
declare
  cid int := (ctx ->> 'correo_id')::int;
  chat bigint := (ctx ->> 'chat_id')::bigint;
  tin int := coalesce((resp -> 'usage' ->> 'input_tokens')::int, 0);
  tout int := coalesce((resp -> 'usage' ->> 'output_tokens')::int, 0);
  inp jsonb;
begin
  insert into uso_ia (participante_id, tokens_entrada, tokens_salida, costo_usd, herramienta, error)
  values ((ctx ->> 'participante_id')::int, tin, tout,
          (tin * fn_cfg_txt('ia_precio_entrada')::numeric + tout * fn_cfg_txt('ia_precio_salida')::numeric) / 1000000,
          '__correo', case when resp -> 'content' is null then left(resp::text, 300) end);

  select b -> 'input' into inp from jsonb_array_elements(coalesce(resp -> 'content', '[]'::jsonb)) b
   where b ->> 'type' = 'tool_use' limit 1;

  -- Si la IA falló, mejor un aviso de más que un correo importante perdido.
  if inp is null then
    update correos set avisado = true, resumen = '(sin IA)' where id = cid;
    return jsonb_build_array(fn_send(chat, fn_correo_aviso(cid, null, false)));
  end if;

  update correos set avisado = coalesce((inp ->> 'avisar')::boolean, false), resumen = left(inp ->> 'resumen', 300)
   where id = cid;
  if not coalesce((inp ->> 'avisar')::boolean, false) then return '[]'::jsonb; end if;
  return jsonb_build_array(fn_send(chat,
    fn_correo_aviso(cid, left(inp ->> 'resumen', 300), coalesce((inp ->> 'urgente')::boolean, false))));
end $$;

grant select, insert, update, delete on notas, gastos, cumpleanos, agenda_avisos, correos to reto_app;
grant usage, select on all sequences in schema public to reto_app;
grant execute on all functions in schema public to reto_app;
commit;
