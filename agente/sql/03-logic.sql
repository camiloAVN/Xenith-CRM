-- Lógica del bot del reto. Cada función devuelve un arreglo JSON de "acciones"
-- [{metodo, params}] que n8n ejecuta tal cual contra la API de Telegram.
\set ON_ERROR_STOP on
begin;

alter table evidencias add column if not exists aviso_borrador_en timestamptz;

-- Minutos de anticipación con los que avisa cada recordatorio. Un recordatorio
-- que llega DESPUÉS de la hora no sirve de nada: llega cuando ya no puedes
-- hacer nada al respecto.
alter table recordatorios add column if not exists anticipo_min int not null default 15;

-- Recordatorios que se repiten. Al marcar ✅ Hecho (o si se deja pasar un
-- ciclo entero) el mismo recordatorio salta a la siguiente vez.
alter table recordatorios add column if not exists repetir text
  check (repetir in ('diario', 'laborables', 'semanal', 'mensual', 'anual'));

-- Desde el 12-dic-2026 el reto lo sigue UNA sola persona y solo por privado.
-- Los demás usan el bot para recordatorios y tareas de Xenith; el grupo se cerró.
insert into config (clave, valor, descripcion) values
  ('reto_participante', '"camilo"', 'Slug de la única persona que sigue en el reto'),
  ('reto_aviso_hora', '19', 'Hora (Bogotá) del único aviso diario del reto, si ese día no subió nada')
on conflict (clave) do nothing;

-- Fuera del reto: las metas colectivas y las personales de quien se bajó.
-- Las grupales "individuales" (dominadas, salsa, comunicación) siguen.
update metas set activa = false
 where activa
   and (alcance = 'GRUPAL_COLECTIVA'
        or (alcance = 'PERSONAL' and participante_id is distinct from
            (select p.id from participantes p join config c on c.clave = 'reto_participante'
              where p.slug = c.valor #>> '{}')));

-- ------------------------------------------------------------ utilidades

create or replace function fn_cfg_txt(k text) returns text
language sql stable as $$ select valor #>> '{}' from config where clave = k $$;

create or replace function fn_reto_id() returns int
language sql stable as $$ select id from participantes where slug = fn_cfg_txt('reto_participante') $$;

-- null entra, null sale: así los coalesce(' · ' || fn_html(x), '') funcionan
create or replace function fn_html(t text) returns text
language sql immutable as $$
  select replace(replace(replace(t, '&', '&amp;'), '<', '&lt;'), '>', '&gt;')
$$;

create or replace function fn_nombre(p participantes) returns text
language sql stable as $$ select coalesce(p.apodo, split_part(p.nombre, ' ', 1)) $$;

create or replace function fn_mencion(p participantes) returns text
language sql stable as $$
  select case when p.telegram_user_id is null then fn_html(fn_nombre(p))
              else '<a href="tg://user?id=' || p.telegram_user_id || '">' || fn_html(fn_nombre(p)) || '</a>' end
$$;

create or replace function fn_emoji(categoria text) returns text
language sql immutable as $$
  select case categoria
    when 'físico' then '💪' when 'económico' then '💰' when 'intelectual' then '📚'
    when 'idiomas' then '🗣' when 'profesional' then '🎓' when 'creativo' then '🎵'
    when 'mental' then '♟️' when 'social' then '🤝' when 'salud' then '🌿' else '🎯' end
$$;

-- 1500 → "1.500" · 18.5 → "18,5"
create or replace function fn_num(n numeric) returns text
language sql immutable as $$
  select translate(rtrim(to_char(n, 'FM999,999,999,990.99'), '.'), ',.', '.,')
$$;

-- Interpreta cifras escritas a mano: "1.500", "18,5", "15M", "200k", "+1"
create or replace function fn_parse_num(t text) returns numeric
language plpgsql immutable as $$
declare
  s text := lower(regexp_replace(coalesce(t, ''), '\s|\$|cop|%|kg|\+', '', 'g'));
  mult numeric := 1;
begin
  if s ~ 'm$' then mult := 1000000; s := left(s, -1);
  elsif s ~ 'k$' then mult := 1000; s := left(s, -1);
  end if;
  if s ~ '^\d{1,3}(\.\d{3})+(,\d+)?$' then s := replace(replace(s, '.', ''), ',', '.');
  elsif s ~ '^\d{1,3}(,\d{3})+(\.\d+)?$' then s := replace(s, ',', '');
  elsif s ~ '^\d+,\d+$' then s := replace(s, ',', '.');
  end if;
  if s !~ '^\d+(\.\d+)?$' then return null; end if;
  return s::numeric * mult;
end $$;

create or replace function fn_barra(pct numeric) returns text
language sql immutable as $$
  select repeat('▓', round(coalesce(pct, 0) / 10)::int) || repeat('░', 10 - round(coalesce(pct, 0) / 10)::int)
$$;

-- Fracción del reto transcurrida (0 antes de empezar, 100 al terminar)
create or replace function fn_ritmo_pct() returns numeric
language sql stable as $$
  select round(least(greatest(
    extract(epoch from now() - fn_cfg_txt('reto_inicio')::timestamptz)
    / extract(epoch from fn_cfg_txt('reto_fin')::timestamptz - fn_cfg_txt('reto_inicio')::timestamptz), 0), 1) * 100, 1)
$$;

-- Corre un aviso fuera del horario de silencio (hora Bogotá)
create or replace function fn_siguiente_aviso(ts timestamptz) returns timestamptz
language plpgsql stable as $$
declare
  loc timestamp := ts at time zone 'America/Bogota';
  desde int := (fn_cfg_txt('horario_silencio')::jsonb ->> 'desde')::int;
  hasta int := (fn_cfg_txt('horario_silencio')::jsonb ->> 'hasta')::int;
  h int := extract(hour from loc);
begin
  if h >= desde then return (loc::date + 1 + make_interval(hours => hasta)) at time zone 'America/Bogota'; end if;
  if h < hasta then return (loc::date + make_interval(hours => hasta)) at time zone 'America/Bogota'; end if;
  return ts;
end $$;

-- Siguiente vez de un recordatorio que se repite (calculado en hora Bogotá)
create or replace function fn_siguiente_ocurrencia(ts timestamptz, regla text) returns timestamptz
language plpgsql stable as $$
declare
  l timestamp := (ts at time zone 'America/Bogota') + case regla
    when 'semanal' then interval '7 days' when 'mensual' then interval '1 month'
    when 'anual' then interval '1 year' else interval '1 day' end;
begin
  if regla = 'laborables' then
    while extract(isodow from l) > 5 loop l := l + interval '1 day'; end loop;
  end if;
  return l at time zone 'America/Bogota';
end $$;

-- La primera vez que todavía no ha pasado
create or replace function fn_proxima_vez(ts timestamptz, regla text) returns timestamptz
language plpgsql stable as $$
begin
  loop
    ts := fn_siguiente_ocurrencia(ts, regla);
    exit when ts > now();
  end loop;
  return ts;
end $$;

create or replace function fn_repetir_texto(regla text, ts timestamptz) returns text
language sql stable as $$
  select case regla
    when 'diario' then 'todos los días' when 'laborables' then 'de lunes a viernes'
    when 'semanal' then 'cada ' || (array['domingo','lunes','martes','miércoles','jueves','viernes','sábado'])
                                   [extract(dow from ts at time zone 'America/Bogota')::int + 1]
    when 'mensual' then 'cada mes' when 'anual' then 'cada año' end
$$;

-- ------------------------------------------------------------ acciones de Telegram

create or replace function fn_accion(metodo text, params jsonb) returns jsonb
language sql immutable as $$ select jsonb_build_object('metodo', metodo, 'params', jsonb_strip_nulls(params)) $$;

create or replace function fn_send(chat bigint, texto text, markup jsonb default null, reply_to bigint default null)
returns jsonb language sql immutable as $$
  select fn_accion('sendMessage', jsonb_build_object(
    'chat_id', chat, 'text', texto, 'parse_mode', 'HTML', 'reply_markup', markup,
    'link_preview_options', jsonb_build_object('is_disabled', true),
    'reply_parameters', case when reply_to is not null
      then jsonb_build_object('message_id', reply_to, 'allow_sending_without_reply', true) end))
$$;

create or replace function fn_edit(chat bigint, msg bigint, texto text, markup jsonb default null)
returns jsonb language sql immutable as $$
  select fn_accion('editMessageText', jsonb_build_object(
    'chat_id', chat, 'message_id', msg, 'text', texto, 'parse_mode', 'HTML', 'reply_markup', markup,
    'link_preview_options', jsonb_build_object('is_disabled', true)))
$$;

create or replace function fn_answer(cq_id text, texto text, alerta boolean default false)
returns jsonb language sql immutable as $$
  select fn_accion('answerCallbackQuery', jsonb_build_object('callback_query_id', cq_id, 'text', texto, 'show_alert', alerta))
$$;

create or replace function fn_boton(texto text, data text) returns jsonb
language sql immutable as $$ select jsonb_build_object('text', texto, 'callback_data', data) $$;

-- ------------------------------------------------------------ textos

-- La ayuda depende de quién la pide: solo quien sigue en el reto ve esa parte.
drop function if exists fn_texto_ayuda();
create or replace function fn_texto_ayuda(pid int default null) returns text
language sql stable as $$
  select E'🤖 <b>Yarvinson</b>\n\n'
      || E'Escríbeme normal (o mándame una nota de voz): «recuérdame mañana a las 8 llamar al banco».\n\n'
      || E'/tareas — tus pendientes en Xenith\n'
      || E'/equipo — cómo va cada uno con lo suyo\n'
      || E'/recordatorios — tus recordatorios\n'
      || E'/uso — consumo de IA, voz y servidor'
      || case when pid is not null and pid = fn_asistente_id() then
           E'\n\n🗂 <b>Tu secretaria</b> (háblame normal)\n'
        || E'📅 «agéndame reunión el jueves a las 3» · «¿qué tengo mañana?»\n'
        || E'⏰ «recuérdame todos los lunes a las 9 revisar el sprint»\n'
        || E'📝 «anota que…» · «pendiente: enviar contrato» · «¿qué pendientes tengo?»\n'
        || E'💸 «gasté 30 mil en almuerzo» · /gastos — tu año mes a mes\n'
        || E'🎂 «¿qué cumpleaños vienen?»\n'
        || E'📧 Te aviso los correos importantes de tu correo de Xenith\n'
        || E'☀️ Resumen del día a las 7 am'
         else '' end
      || case when pid is not null and pid = fn_reto_id() then
           E'\n\n🎯 <b>Tu reto</b>\n'
        || E'📸 Mándame una foto o video, me dices a qué meta va y queda registrada.\n'
        || E'/metas — tu avance'
         else '' end
$$;

create or replace function fn_texto_puntos() returns text
language sql stable as $$
  select E'🏆 <b>Tabla de puntos</b>\n\n' || coalesce(string_agg(
           case r.pos when 1 then '🥇' when 2 then '🥈' when 3 then '🥉' else r.pos || '.' end
           || ' ' || fn_html(coalesce(r.apodo, split_part(r.nombre, ' ', 1)))
           || ' — <b>' || fn_num(r.puntos) || '</b> pts'
           || ' <i>(' || r.evidencias_aprobadas || ' evidencias)</i>', E'\n' order by r.pos), 'Aún no hay puntos.')
    from (select v.*, rank() over (order by v.puntos desc) as pos from v_puntos v) r
$$;

create or replace function fn_detalle_avance(tipo meta_tipo, actual numeric, objetivo numeric, unidad text, pct numeric)
returns text language sql immutable as $$
  select case
    when tipo = 'HITO' then case when pct >= 100 then '✅ cumplida' else 'pendiente' end
    when tipo = 'NIVEL' and actual is null then 'sin registro aún'
    when tipo = 'NIVEL' then 'va en ' || fn_num(actual) || ' / ' || fn_num(objetivo) || coalesce(' ' || fn_html(unidad), '')
    else fn_num(coalesce(actual, 0)) || ' / ' || fn_num(objetivo) || coalesce(' ' || fn_html(unidad), '') end
$$;

-- Detalle de las metas de una persona (sin ella: la que sigue en el reto).
create or replace function fn_texto_avance(pid int) returns text
language sql stable as $$
  select E'🎯 <b>Metas de ' || fn_html(fn_nombre(p)) || E'</b>\n<i>Ritmo esperado: ' || fn_num(fn_ritmo_pct()) || E' %</i>\n\n'
      || string_agg(fn_emoji(a.categoria) || ' ' || fn_html(a.titulo)
           || E'\n' || fn_barra(a.progreso_pct) || ' ' || fn_num(a.progreso_pct) || ' % · '
           || fn_detalle_avance(a.tipo, a.actual, a.objetivo, a.unidad, a.progreso_pct),
           E'\n\n' order by (a.alcance <> 'PERSONAL'), a.meta_id)
    from participantes p
    join v_avance a on a.participante_id = p.id
   where p.id = coalesce(pid, fn_reto_id())
   group by p.id
$$;

-- ------------------------------------------------------------ evidencias

create or replace function fn_teclado_metas(eid int) returns jsonb
language sql stable as $$
  select jsonb_build_object('inline_keyboard',
    coalesce(jsonb_agg(jsonb_build_array(fn_boton(
        left(fn_emoji(m.categoria) || ' ' || case when m.alcance <> 'PERSONAL' then '👥 ' else '' end || m.titulo, 60),
        'em:' || eid || ':' || m.id))
      order by (m.alcance <> 'PERSONAL'), m.id), '[]'::jsonb)
    || jsonb_build_array(jsonb_build_array(fn_boton('🗑 Descartar', 'ex:' || eid))))
  from evidencias e
  join metas m on m.activa and (m.participante_id = e.participante_id or m.alcance <> 'PERSONAL')
  where e.id = eid
$$;

create or replace function fn_texto_pregunta_meta(eid int) returns text
language sql stable as $$
  select '📸 ' || fn_mencion(p) || E', ¿a qué meta corresponde esta evidencia?\n<i>#E' || e.id || '</i>'
    from evidencias e join participantes p on p.id = e.participante_id where e.id = eid
$$;

-- Segundo paso: cuánto aporta la evidencia, según el tipo de meta
create or replace function fn_paso_cantidad(eid int) returns jsonb
language plpgsql stable as $$
declare
  e evidencias;
  m metas;
  d meta_dimensiones;
  titulo text;
  filas jsonb;
  texto text;
  pie jsonb;
begin
  select * into e from evidencias where id = eid;
  select * into m from metas where id = e.meta_id;
  select * into d from meta_dimensiones where id = e.dimension_id;
  titulo := '<b>' || fn_html(m.titulo) || '</b>' || coalesce(' · ' || fn_html(d.nombre), '');
  pie := jsonb_build_array(fn_boton('↩️ Cambiar meta', 'eb:' || eid), fn_boton('🗑 Descartar', 'ex:' || eid));

  if m.tipo = 'ACUMULATIVA' then
    texto := '➕ ¿Cuánto suma a ' || titulo || '?';
    filas := jsonb_build_array(
      jsonb_build_array(fn_boton('+1', 'eq:' || eid || ':1'), fn_boton('+2', 'eq:' || eid || ':2'), fn_boton('+3', 'eq:' || eid || ':3')),
      jsonb_build_array(fn_boton('✏️ Otra cantidad', 'er:' || eid)),
      jsonb_build_array(fn_boton('💪 Solo constancia (no suma)', 'eq:' || eid || ':c')));
  elsif m.tipo = 'NIVEL' then
    texto := '📍 ¿En cuánto vas en ' || titulo || coalesce(' (' || fn_html(m.unidad) || ')', '')
          || E'?\n<b>Responde a este mensaje</b> con el número.';
    filas := jsonb_build_array(jsonb_build_array(fn_boton('💪 Solo constancia (sin valor nuevo)', 'eq:' || eid || ':c')));
  elsif m.tipo = 'HITO' then
    texto := '🏁 ¿Esta evidencia es la prueba final de ' || titulo || '?';
    filas := jsonb_build_array(
      jsonb_build_array(fn_boton('💪 Es un avance', 'eq:' || eid || ':c')),
      jsonb_build_array(fn_boton('🏁 Es la prueba final', 'eq:' || eid || ':1')));
  elsif m.tipo = 'HABITO' then
    texto := '🏋️ ¿Cuenta como día cumplido de ' || titulo || '?';
    filas := jsonb_build_array(
      jsonb_build_array(fn_boton('✅ Día cumplido', 'eq:' || eid || ':1')),
      jsonb_build_array(fn_boton('💪 Solo constancia', 'eq:' || eid || ':c')));
  else -- ABSTINENCIA
    texto := '🧪 ¿Es la prueba del mes de ' || titulo || '?';
    filas := jsonb_build_array(
      jsonb_build_array(fn_boton('🧪 Prueba negativa del mes', 'eq:' || eid || ':1')),
      jsonb_build_array(fn_boton('💪 Solo constancia', 'eq:' || eid || ':c')));
  end if;

  return jsonb_build_object(
    'texto', texto || E'\n<i>#E' || eid || '</i>',
    'teclado', jsonb_build_object('inline_keyboard', filas || jsonb_build_array(pie)));
end $$;

create or replace function fn_tarjeta(eid int) returns text
language sql stable as $$
  select '📸 <b>Evidencia #' || e.id || '</b> de ' || fn_mencion(p)
      || E'\n' || fn_emoji(m.categoria) || ' ' || fn_html(m.titulo) || coalesce(' · ' || fn_html(d.nombre), '')
      || E'\n' || case
           when e.cantidad is null then '💪 Constancia'
           when m.tipo = 'ACUMULATIVA' then '➕ Suma ' || fn_num(e.cantidad) || coalesce(' ' || fn_html(m.unidad), '')
           when m.tipo = 'NIVEL' then '📍 Nuevo valor: ' || fn_num(e.cantidad) || coalesce(' ' || fn_html(m.unidad), '')
           when m.tipo = 'HITO' then '🏁 Prueba final'
           when m.tipo = 'HABITO' then '✅ Día cumplido'
           else '🧪 Prueba del mes' end
      || coalesce(E'\n📝 ' || fn_html(e.nota), '')
    from evidencias e
    join participantes p on p.id = e.participante_id
    join metas m on m.id = e.meta_id
    left join meta_dimensiones d on d.id = e.dimension_id
   where e.id = eid
$$;

-- Cómo quedó la meta de una evidencia, en una línea con barra
create or replace function fn_avance_meta(eid int) returns text
language sql stable as $$
  select fn_emoji(m.categoria) || ' ' || fn_html(m.titulo) || ': '
      || fn_barra(a.progreso_pct) || ' ' || fn_num(a.progreso_pct) || ' %'
    from evidencias e
    join metas m on m.id = e.meta_id
    join v_avance a on a.meta_id = m.id and a.participante_id = e.participante_id
   where e.id = eid
$$;

-- Sin compañeros no hay quién vote: la evidencia queda aprobada al terminar
-- los pasos y el mensaje del bot se convierte en la tarjeta final.
drop function if exists fn_a_votacion(int, bigint, bigint);
drop function if exists fn_texto_celebracion(int);
create or replace function fn_registrar_evidencia(eid int, chat bigint, msg bigint) returns jsonb
language plpgsql as $$
begin
  update evidencias
     set estado = 'APROBADA', puntos = fn_cfg_txt('puntos_aprobada')::numeric,
         enviada_en = now(), resuelta_en = now(), mensaje_voto_id = msg
   where id = eid;
  return jsonb_build_array(fn_edit(chat, msg,
    fn_tarjeta(eid) || E'\n\n✅ Registrada' || coalesce(E'\n' || fn_avance_meta(eid), '')));
end $$;

-- ------------------------------------------------------------ recordatorios

-- Lo usa el agente de IA. `para` acepta slug, nombre, apodo o 'yo'.
-- La firma cambio (se agrego `anticipo`): sin el drop, `create or replace`
-- deja la version vieja conviviendo y toda llamada queda ambigua.
drop function if exists fn_crear_recordatorio(bigint, text, text, timestamptz);
drop function if exists fn_crear_recordatorio(bigint, text, text, timestamptz, int);

create or replace function fn_crear_recordatorio(
  creador_tg bigint, para text, texto text, cuando timestamptz, anticipo int default null, repite text default null)
returns jsonb language plpgsql as $$
declare
  yo participantes;
  destino participantes;
  r recordatorios;
  anticipo_real int := greatest(0, coalesce(anticipo, fn_cfg_txt('recordatorio_anticipo_min')::int, 15));
  primer_aviso timestamptz;
begin
  select * into yo from participantes where telegram_user_id = creador_tg;
  if yo.id is null then return jsonb_build_object('ok', false, 'error', 'Quien crea el recordatorio no está registrado'); end if;
  if lower(coalesce(para, 'yo')) in ('yo', 'me', 'mí', 'mi') then destino := yo;
  else
    select * into destino from participantes
     where lower(para) in (lower(slug), lower(nombre), lower(coalesce(apodo, '')), lower(split_part(nombre, ' ', 1)))
     limit 1;
  end if;
  if destino.id is null then return jsonb_build_object('ok', false, 'error', 'No encontré a ' || para); end if;

  -- Si faltan menos minutos que la anticipación, el aviso sale ya: mejor
  -- "es en 5 minutos" que un recordatorio que nunca alcanzó a avisar.
  primer_aviso := greatest(cuando - make_interval(mins => anticipo_real), now());

  insert into recordatorios (creado_por, para, texto, vence_en, intervalo_min, anticipo_min, proximo_aviso, repetir)
  values (yo.id, destino.id, texto, cuando, fn_cfg_txt('recordatorio_intervalo_min')::int,
          anticipo_real, primer_aviso, nullif(repite, 'nunca'))
  returning * into r;
  return jsonb_build_object('ok', true, 'id', r.id, 'para', fn_nombre(destino),
    'anticipo_min', anticipo_real,
    'primer_aviso', to_char(primer_aviso at time zone 'America/Bogota', 'YYYY-MM-DD HH24:MI'),
    'cuando', to_char(cuando at time zone 'America/Bogota', 'YYYY-MM-DD HH24:MI'));
end $$;

-- ------------------------------------------------------------ callbacks (botones)

create or replace function fn_callback(cq jsonb, yo participantes) returns jsonb
language plpgsql as $$
declare
  partes text[] := string_to_array(cq ->> 'data', ':');
  accion text := partes[1];
  chat bigint := (cq -> 'message' -> 'chat' ->> 'id')::bigint;
  msg bigint := (cq -> 'message' ->> 'message_id')::bigint;
  cq_id text := cq ->> 'id';
  acts jsonb := '[]'::jsonb;
  toast text;
  e evidencias;
  otro participantes;
  r recordatorios;
  paso jsonb;
begin
  -- Registro: "soy fulano"
  if accion = 'id' then
    if yo.id is not null then
      return jsonb_build_array(fn_answer(cq_id, 'Ya estás registrado como ' || fn_nombre(yo)));
    end if;
    update participantes set telegram_user_id = (cq -> 'from' ->> 'id')::bigint,
           telegram_username = cq -> 'from' ->> 'username'
     where id = partes[2]::int and telegram_user_id is null
     returning * into otro;
    if otro.id is null then
      return jsonb_build_array(fn_answer(cq_id, 'Esa persona ya está registrada.', true));
    end if;
    return jsonb_build_array(
      fn_edit(chat, msg, '✅ ' || fn_mencion(otro) || E' quedó registrado.\n\n' || fn_texto_ayuda(otro.id)),
      fn_answer(cq_id, 'Registrado'));
  end if;

  if yo.id is null then
    return jsonb_build_array(fn_answer(cq_id, 'Primero regístrate con /soy', true));
  end if;

  -- Recordatorio cumplido. Si se repite, salta a la siguiente vez.
  if accion = 'rh' then
    update recordatorios
       set estado = case when repetir is null then 'HECHO' else estado end,
           hecho_en = now(),
           vence_en = case when repetir is null then vence_en else fn_proxima_vez(vence_en, repetir) end,
           avisos_enviados = case when repetir is null then avisos_enviados else 0 end,
           proximo_aviso = case when repetir is null then proximo_aviso
                                else greatest(fn_proxima_vez(vence_en, repetir) - make_interval(mins => anticipo_min), now()) end
     where id = partes[2]::int and para = yo.id and estado = 'PENDIENTE'
     returning * into r;
    if r.id is null then return jsonb_build_array(fn_answer(cq_id, 'Ese recordatorio ya estaba cerrado.')); end if;
    acts := jsonb_build_array(fn_edit(chat, msg, E'✅ <s>' || fn_html(r.texto) || '</s>'
      || case when r.repetir is not null then E'
🔁 Próxima: ' || fn_fecha_corta(r.vence_en) else '' end),
      fn_answer(cq_id, '¡Hecho!'));
    if r.creado_por <> r.para then
      select * into otro from participantes where id = r.creado_por;
      if otro.telegram_user_id is not null then
        acts := acts || fn_send(otro.telegram_user_id, '✅ ' || fn_html(fn_nombre(yo)) || ' completó: ' || fn_html(r.texto));
      end if;
    end if;
    return acts;
  end if;

  -- Botones de votación de tarjetas viejas del grupo: ya no hay votos.
  if accion in ('va', 'vr') then
    return jsonb_build_array(fn_answer(cq_id, 'El reto ya no tiene votaciones.'));
  end if;

  select * into e from evidencias where id = partes[2]::int;
  if e.id is null then return jsonb_build_array(fn_answer(cq_id, 'Esa evidencia ya no existe.')); end if;
  select * into otro from participantes where id = e.participante_id;

  -- Pasos del dueño de la evidencia
  if e.participante_id <> yo.id then
    return jsonb_build_array(fn_answer(cq_id, 'Esta evidencia es de ' || fn_nombre(otro) || '.'));
  end if;
  if e.estado <> 'BORRADOR' then
    return jsonb_build_array(fn_answer(cq_id, 'Esta evidencia ya quedó registrada.'));
  end if;

  if accion = 'em' then
    update evidencias set meta_id = partes[3]::int, dimension_id = null, cantidad = null where id = e.id;
    if exists (select 1 from meta_dimensiones where meta_id = partes[3]::int) then
      acts := jsonb_build_array(fn_edit(chat, msg,
        E'🗂 ¿De qué línea de negocio es?\n<i>#E' || e.id || '</i>',
        (select jsonb_build_object('inline_keyboard',
                  jsonb_agg(jsonb_build_array(fn_boton(d.nombre, 'ed:' || e.id || ':' || d.id)) order by d.id)
                  || jsonb_build_array(jsonb_build_array(fn_boton('↩️ Cambiar meta', 'eb:' || e.id))))
           from meta_dimensiones d where d.meta_id = partes[3]::int)));
    else
      paso := fn_paso_cantidad(e.id);
      acts := jsonb_build_array(fn_edit(chat, msg, paso ->> 'texto', paso -> 'teclado'));
    end if;
  elsif accion = 'ed' then
    update evidencias set dimension_id = partes[3]::int where id = e.id;
    paso := fn_paso_cantidad(e.id);
    acts := jsonb_build_array(fn_edit(chat, msg, paso ->> 'texto', paso -> 'teclado'));
  elsif accion = 'eq' then
    update evidencias set cantidad = case when partes[3] = 'c' then null else partes[3]::numeric end where id = e.id;
    acts := fn_registrar_evidencia(e.id, chat, msg);
  elsif accion = 'er' then
    acts := jsonb_build_array(fn_edit(chat, msg,
      E'✏️ <b>Responde a este mensaje</b> con la cantidad.\n<i>#E' || e.id || '</i>',
      jsonb_build_object('inline_keyboard', jsonb_build_array(jsonb_build_array(fn_boton('↩️ Cambiar meta', 'eb:' || e.id))))));
  elsif accion = 'eb' then
    update evidencias set meta_id = null, dimension_id = null, cantidad = null where id = e.id;
    acts := jsonb_build_array(fn_edit(chat, msg, fn_texto_pregunta_meta(e.id), fn_teclado_metas(e.id)));
  elsif accion = 'ex' then
    delete from evidencias where id = e.id;
    acts := jsonb_build_array(fn_edit(chat, msg, '🗑 Evidencia descartada.'));
  end if;
  return acts || fn_answer(cq_id, null);
end $$;

-- ------------------------------------------------------------ mensajes

create or replace function fn_mensaje(msg jsonb, yo participantes) returns jsonb
language plpgsql as $$
declare
  chat bigint := (msg -> 'chat' ->> 'id')::bigint;
  msg_id bigint := (msg ->> 'message_id')::bigint;
  texto text := coalesce(msg ->> 'text', '');
  cmd text;
  en_reto boolean := yo.id is not null and yo.id = fn_reto_id();
  archivo text;
  eid int;
  e evidencias;
  n numeric;
begin
  -- Desde el 12-dic-2026 el bot solo vive por privado: si lo meten a un grupo, se sale.
  if coalesce(msg -> 'chat' ->> 'type', '') <> 'private' then
    return jsonb_build_array(fn_accion('leaveChat', jsonb_build_object('chat_id', chat)));
  end if;

  if texto like '/%' then
    cmd := lower(split_part(split_part(texto, ' ', 1), '@', 1));
  end if;

  archivo := coalesce(
    msg -> 'photo' -> -1 ->> 'file_id',
    msg -> 'video' ->> 'file_id',
    msg -> 'video_note' ->> 'file_id',
    case when msg -> 'document' ->> 'mime_type' ~ '^(image|video)/' then msg -> 'document' ->> 'file_id' end);

  -- Desconocido: que diga quién es
  if yo.id is null then
    if not exists (select 1 from participantes where telegram_user_id is null) then
      return jsonb_build_array(fn_send(chat, 'No te reconozco. Este bot es solo para el equipo de Xenith.', null, msg_id));
    end if;
    return jsonb_build_array(fn_send(chat, '👋 ¡Hola! Antes de empezar, ¿quién eres?',
      (select jsonb_build_object('inline_keyboard',
                jsonb_agg(jsonb_build_array(fn_boton(fn_nombre(p), 'id:' || p.id)) order by p.id))
         from participantes p where p.telegram_user_id is null),
      msg_id));
  end if;

  if cmd in ('/start', '/ayuda', '/help', '/soy') then return jsonb_build_array(fn_send(chat, fn_texto_ayuda(yo.id))); end if;

  if cmd in ('/metas', '/avance', '/puntos') then
    if not en_reto then
      return jsonb_build_array(fn_send(chat, 'El reto ya no corre para ti. Sigo con tus recordatorios y tus tareas de Xenith.'));
    end if;
    return jsonb_build_array(fn_send(chat, fn_texto_avance(yo.id)));
  end if;

  if cmd = '/equipo' then
    return jsonb_build_array(fn_accion('__tareas', jsonb_build_object('chat_id', chat, 'modo', 'equipo')));
  elsif cmd = '/tareas' then
    if yo.xenith_email is null then
      return jsonb_build_array(fn_send(chat, 'Tu usuario del bot no está enlazado con Xenith todavía.'));
    end if;
    return jsonb_build_array(fn_accion('__tareas', jsonb_build_object('chat_id', chat, 'email', yo.xenith_email)));
  elsif cmd = '/recordatorios' then
    return jsonb_build_array(fn_send(chat, fn_texto_recordatorios(yo.id)));
  elsif cmd = '/uso' then
    return jsonb_build_array(fn_accion('__consumo', jsonb_build_object('chat_id', chat, 'participante_id', yo.id)));
  elsif cmd = '/gastos' and yo.id = fn_asistente_id() then
    return jsonb_build_array(fn_send(chat, fn_texto_gastos(yo.id, 'año')));
  end if;

  -- Evidencia (solo quien sigue en el reto)
  if archivo is not null then
    if not en_reto then
      return jsonb_build_array(fn_send(chat, 'Ya no guardo evidencias del reto para ti. Si es para un recordatorio o una tarea, escríbemelo.', null, msg_id));
    end if;
    insert into evidencias (participante_id, telegram_file_id, telegram_chat_id, telegram_message_id, nota)
    values (yo.id, archivo, chat, msg_id, nullif(trim(msg ->> 'caption'), ''))
    returning id into eid;
    return jsonb_build_array(fn_send(chat, fn_texto_pregunta_meta(eid), fn_teclado_metas(eid), msg_id));
  end if;

  -- Respuesta con una cifra a una pregunta del bot (#E123)
  if (msg -> 'reply_to_message' -> 'from' ->> 'is_bot')::boolean then
    eid := substring(msg -> 'reply_to_message' ->> 'text' from '#E(\d+)')::int;
    if eid is not null then
      select * into e from evidencias where id = eid;
      if e.participante_id = yo.id and e.estado = 'BORRADOR' and e.meta_id is not null then
        n := fn_parse_num(texto);
        if n is null then
          return jsonb_build_array(fn_send(chat, 'No entendí la cifra. Escribe solo el número, por ejemplo 1500 o 18,5.', null, msg_id));
        end if;
        update evidencias set cantidad = n where id = eid;
        return fn_registrar_evidencia(eid, chat, (msg -> 'reply_to_message' ->> 'message_id')::bigint);
      end if;
    end if;
  end if;

  -- Nota de voz: la transcribe el workflow "Reto · Voz" y vuelve por
  -- fn_voz_transcrita (05-voz.sql) como un mensaje normal marcado de voz.
  if msg ? 'voice' then
    if coalesce(fn_cfg_txt('voz_activa'), 'false') <> 'true' then
      return jsonb_build_array(fn_send(chat, 'Por ahora solo leo texto, parcero. Escríbemelo.', null, msg_id));
    end if;
    if (msg -> 'voice' ->> 'duration')::int > fn_cfg_txt('voz_max_segundos')::int then
      return jsonb_build_array(fn_send(chat, '🎙️ Muy larga esa nota (máximo ' || fn_cfg_txt('voz_max_segundos')
        || ' segundos). Resúmela, que no soy psicólogo.', null, msg_id));
    end if;
    return jsonb_build_array(fn_accion('__voz', jsonb_build_object(
      'chat_id', chat, 'file_id', msg -> 'voice' ->> 'file_id', 'participante_id', yo.id,
      'segundos', (msg -> 'voice' ->> 'duration')::int, 'modelo', fn_cfg_txt('voz_stt_modelo'),
      'reply_to', msg_id)));
  end if;

  -- Conversación libre: la atiende el agente de IA
  if cmd is null and texto <> '' then
    return jsonb_build_array(fn_accion('__agente', jsonb_build_object(
      'chat_id', chat, 'texto', texto, 'participante', fn_nombre(yo), 'participante_id', yo.id,
      'telegram_user_id', yo.telegram_user_id)));
  end if;
  return '[]'::jsonb;
end $$;

-- ------------------------------------------------------------ entrada principal

create or replace function fn_procesar_update(u jsonb) returns jsonb
language plpgsql as $$
declare
  yo participantes;
  frm jsonb := coalesce(u -> 'callback_query' -> 'from', u -> 'message' -> 'from');
begin
  if frm is null or (frm ->> 'is_bot')::boolean then return '[]'::jsonb; end if;
  select * into yo from participantes where telegram_user_id = (frm ->> 'id')::bigint;
  if u ? 'callback_query' then return fn_callback(u -> 'callback_query', yo); end if;
  if u ? 'message' then return fn_mensaje(u -> 'message', yo); end if;
  return '[]'::jsonb;
end $$;

-- ------------------------------------------------------------ tareas programadas

-- Cada 15 min: salida del grupo, borradores olvidados y recordatorios
create or replace function fn_tick() returns jsonb
language plpgsql as $$
declare
  acts jsonb := '[]'::jsonb;
  grupo bigint := nullif(fn_cfg_txt('grupo_chat_id'), '')::bigint;
  e record;
  r record;
begin
  -- El reto en grupo se acabó (12-dic-2026): si quedó un grupo registrado,
  -- el bot se despide una vez y se sale.
  if grupo is not null then
    update config set valor = 'null'::jsonb where clave = 'grupo_chat_id';
    acts := acts
      || fn_send(grupo, '👋 Bueno, parceros: hasta aquí llegó el reto en grupo. '
           || 'Sigo por privado con recordatorios y tareas de Xenith. ¡Chao pues!')
      || fn_accion('leaveChat', jsonb_build_object('chat_id', grupo));
  end if;

  -- Borrador sin terminar: un aviso a las 2 h, se descarta a las 48 h
  for e in
    update evidencias set aviso_borrador_en = now()
     where estado = 'BORRADOR' and aviso_borrador_en is null and creada_en <= now() - interval '2 hours'
    returning id, telegram_chat_id, telegram_message_id
  loop
    acts := acts || fn_send(e.telegram_chat_id,
      '⚠️ Te falta decirme a qué meta va esta evidencia. Si no, se descarta en 2 días.',
      null, e.telegram_message_id);
  end loop;
  delete from evidencias where estado = 'BORRADOR' and creada_en <= now() - interval '48 hours';

  -- Recordatorio que se repite y nadie marcó: cuando ya toca avisar la
  -- siguiente vez, la anterior se da por perdida y salta.
  update recordatorios
     set vence_en = fn_siguiente_ocurrencia(vence_en, repetir),
         avisos_enviados = 0,
         proximo_aviso = greatest(fn_siguiente_ocurrencia(vence_en, repetir) - make_interval(mins => anticipo_min), now())
   where estado = 'PENDIENTE' and repetir is not null
     and fn_siguiente_ocurrencia(vence_en, repetir) - make_interval(mins => anticipo_min) <= now();

  -- Agenda del asistente: eventos que empiezan pronto (lo filtra fn_agenda_respuesta)
  if fn_cfg_txt('agenda_activa') = 'true'
     and extract(hour from now() at time zone 'America/Bogota') between 6 and 21 then
    acts := acts || coalesce((select jsonb_build_array(fn_accion('__agenda', jsonb_build_object(
      'accion', 'proximos', 'chat_id', p.telegram_user_id, 'participante_id', p.id,
      'timeMin', fn_iso(now()), 'timeMax', fn_iso(now() + interval '45 minutes'))))
      from participantes p where p.id = fn_asistente_id() and p.telegram_user_id is not null), '[]'::jsonb);
  end if;

  -- Recordatorios personales (por privado)
  for r in
    select rc.*, p.telegram_user_id, c.nombre as creador_nombre, c.apodo as creador_apodo
      from recordatorios rc
      join participantes p on p.id = rc.para
      left join participantes c on c.id = rc.creado_por
     where rc.estado = 'PENDIENTE' and rc.proximo_aviso <= now() and p.telegram_user_id is not null
     for update of rc
  loop
    acts := acts || fn_send(r.telegram_user_id,
      case
        -- Aviso anticipado: todavía hay tiempo de hacerlo.
        when r.vence_en > now() then '⏰ <b>En ' || greatest(1, round(extract(epoch from r.vence_en - now()) / 60))
          || ' min</b> · ' || to_char(r.vence_en at time zone 'America/Bogota', 'HH12:MI am')
        when r.avisos_enviados = 0 then '⏰ <b>Ahora</b>'
        else '⏰ <b>Sigue pendiente</b>' end
      || E'\n' || fn_html(r.texto)
      || case when r.creado_por is distinct from r.para
           then E'\n<i>De ' || fn_html(coalesce(r.creador_apodo, split_part(r.creador_nombre, ' ', 1))) || '</i>' else '' end,
      jsonb_build_object('inline_keyboard', jsonb_build_array(jsonb_build_array(fn_boton('✅ Hecho', 'rh:' || r.id)))));
    update recordatorios
       set avisos_enviados = avisos_enviados + 1,
           -- Tras el aviso anticipado, el siguiente es la HORA EXACTA; de ahí
           -- en adelante insiste cada `intervalo_min`.
           proximo_aviso = fn_siguiente_aviso(
             case when vence_en > now() then vence_en
                  else now() + make_interval(mins => intervalo_min) end)
     where id = r.id;
  end loop;

  return acts;
end $$;

-- Corre cada hora (7–21 h) pero solo actúa a `reto_aviso_hora`: así la hora
-- se cambia en `config` sin tocar n8n. Un solo mensaje al día, como máximo:
--   · si hoy no ha subido nada, un reclamo (lo escribe la IA, con respaldo fijo);
--   · los miércoles, además, la pregunta por su meta más abandonada.
create or replace function fn_recordar_evidencias(hora int) returns jsonb
language plpgsql as $$
declare
  p participantes;
  hoy int;
  ultima timestamptz;
  dias_sin int;
  miercoles boolean := extract(isodow from now() at time zone 'America/Bogota') = 3;
  meta_titulo text;
  meta_ult timestamptz;
  pregunta text;
  respaldo text;
begin
  select * into p from participantes where id = fn_reto_id();
  if p.telegram_user_id is null or hora <> fn_cfg_txt('reto_aviso_hora')::int
     or now() < fn_cfg_txt('reto_inicio')::timestamptz or now() > fn_cfg_txt('reto_fin')::timestamptz then
    return '[]'::jsonb;
  end if;

  select evidencias_hoy into hoy from v_evidencias_hoy where participante_id = p.id;
  select max(creada_en) into ultima from evidencias where participante_id = p.id and estado <> 'RECHAZADA';
  dias_sin := (now() at time zone 'America/Bogota')::date - (ultima at time zone 'America/Bogota')::date;

  if miercoles then
    select m.titulo,
           (select max(e.creada_en) from evidencias e
             where e.meta_id = m.id and e.participante_id = p.id and e.estado in ('APROBADA', 'AUTO_APROBADA')) as ult
      into meta_titulo, meta_ult
      from metas m
     where m.activa and (m.participante_id = p.id or m.alcance = 'GRUPAL_INDIVIDUAL')
     order by 2 nulls first, random()
     limit 1;
    pregunta := '🤔 ¿Cómo vas con <b>' || fn_html(meta_titulo) || '</b>? '
      || case when meta_ult is null then 'Todavía no has subido nada de esa meta.'
              else 'Tu última evidencia fue hace ' || extract(day from now() - meta_ult)::int || ' días.' end;
  end if;

  if hoy > 0 then
    return case when pregunta is null then '[]'::jsonb else jsonb_build_array(fn_send(p.telegram_user_id, pregunta)) end;
  end if;

  respaldo := '🌆 ' || fn_html(fn_nombre(p)) || ', hoy no has subido nada del reto. Una foto y listo 📸'
    || coalesce(E'\n' || pregunta, '');

  return jsonb_build_array(fn_accion('__agente', jsonb_build_object(
    'chat_id', p.telegram_user_id,
    'participante_id', p.id,
    'modo', 'arenga',
    'fallback', respaldo,
    'texto',
      'Son las ' || hora || ':00 en Bogotá, día ' ||
      greatest(1, (now()::date - fn_cfg_txt('reto_inicio')::timestamptz::date)) || ' de 365 del reto.' || E'\n' ||
      fn_nombre(p) || ' NO ha subido evidencia hoy. ' ||
      case when ultima is null then 'Nunca ha subido nada.'
           when dias_sin = 1 then 'Su última evidencia fue ayer.'
           else 'Lleva ' || dias_sin || ' días sin subir nada.' end || E'\n' ||
      coalesce('Pregúntale también cómo va con la meta "' || meta_titulo || '": '
        || case when meta_ult is null then 'nunca ha subido nada de ella.'
                else 'no la toca hace ' || extract(day from now() - meta_ult)::int || ' días.' end || E'\n', '') ||
      'Escríbele el mensaje.')));
end $$;

-- Domingo en la noche, por privado a quien sigue en el reto
create or replace function fn_resumen_semanal() returns jsonb
language plpgsql as $$
declare
  p participantes;
  semana int := floor(extract(epoch from now() - fn_cfg_txt('reto_inicio')::timestamptz) / 604800)::int + 1;
  n int;
begin
  select * into p from participantes where id = fn_reto_id();
  if p.telegram_user_id is null or now() < fn_cfg_txt('reto_inicio')::timestamptz then return '[]'::jsonb; end if;

  select count(*) into n from evidencias
   where participante_id = p.id and estado in ('APROBADA', 'AUTO_APROBADA') and resuelta_en >= now() - interval '7 days';

  return jsonb_build_array(fn_send(p.telegram_user_id,
    E'📊 <b>Resumen semanal</b> — semana ' || least(semana, 52) || E' de 52\n'
    || case when n = 0 then 'Esta semana no subiste ninguna evidencia.'
            when n = 1 then 'Esta semana subiste 1 evidencia.'
            else 'Esta semana subiste ' || n || ' evidencias.' end
    || E'\n\n' || fn_texto_avance(p.id)));
end $$;

grant execute on all functions in schema public to reto_app;
commit;
