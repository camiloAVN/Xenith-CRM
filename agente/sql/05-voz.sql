-- Notas de voz por privado: Groq transcribe, el agente responde igual que con
-- texto y ElevenLabs lo devuelve con la voz costeña. Idempotente: editar y reaplicar.
--   ssh railway-postgres 'psql -U postgres -d reto -q' < agente/sql/05-voz.sql
-- Depende de 03-logic.sql y 04-agente.sql. fn_mensaje (03) manda '__voz' y
-- fn_agente_responder (04) llama fn_voz_respuesta: los dos ganchos viven allá.
\set ON_ERROR_STOP on
begin;

-- Una fila por nota transcrita (stt) o por respuesta hablada (tts): sirve para
-- los topes y para /uso. Groq es gratis; lo que cuesta son los caracteres de ElevenLabs.
create table if not exists uso_voz (
  id serial primary key,
  participante_id int not null references participantes (id),
  creado_en timestamptz not null default now(),
  tipo text not null check (tipo in ('stt', 'tts')),
  segundos int not null default 0,
  caracteres int not null default 0,
  error text
);
create index if not exists uso_voz_idx on uso_voz (participante_id, creado_en);

insert into config (clave, valor, descripcion) values
  ('voz_activa', 'true', 'Apaga todo lo de voz (entrada y salida) sin tocar código'),
  ('voz_id', '""', 'Voice ID de ElevenLabs (la voz costeña)'),
  ('voz_modelo', '"eleven_flash_v2_5"', 'Modelo de ElevenLabs: eleven_flash_v2_5 (0,5 créditos/carácter) o eleven_multilingual_v2 (1, más fiel al acento)'),
  ('voz_stt_modelo', '"whisper-large-v3-turbo"', 'Modelo de Groq para transcribir'),
  ('voz_max_segundos', '90', 'Largo máximo de una nota de voz que se transcribe'),
  ('voz_respuestas_dia', '15', 'Respuestas habladas por persona y día; pasado eso, responde con texto'),
  ('voz_caracteres_mes', '25000', 'Caracteres hablados al mes sumando a todos (el plan Starter trae 30k créditos)'),
  ('voz_max_caracteres', '350', 'Una respuesta más larga que esto (listas, avances) sale como texto'),
  ('voz_ajustes', '{"stability": 0.4, "similarity_boost": 0.85, "style": 0.6, "use_speaker_boost": true, "speed": 1.0}',
   'voice_settings de ElevenLabs: menos stability y más style = más exagerada'),
  ('voz_groq_seg_dia', '28800', 'Segundos de audio al día que regala la capa gratis de Groq (whisper)'),
  ('railway_incluido_usd', '5', 'Uso que trae incluido el plan Hobby de Railway por ciclo')
on conflict (clave) do nothing;
-- La voz exagerada pide el modelo multilingüe: Flash ignora `style`.
-- 25k caracteres a 1 crédito cada uno siguen cabiendo en los 30k del Starter.
update config set valor = '"eleven_multilingual_v2"' where clave = 'voz_modelo' and valor = '"eleven_flash_v2_5"';

-- Lo que se le pasa a ElevenLabs: sin HTML, sin entidades y sin emojis (los lee raro).
create or replace function fn_texto_hablable(t text) returns text
language sql immutable as $$
  select trim(regexp_replace(regexp_replace(
    replace(replace(replace(replace(regexp_replace(coalesce(t, ''), '<[^>]+>', '', 'g'),
      '&lt;', '<'), '&gt;', '>'), '&quot;', '"'), '&amp;', '&'),
    '[\U0001F000-\U0001FFFF☀-➿⬀-⯿️‍]', '', 'g'),
    '\s+', ' ', 'g'))
$$;

-- El bot se llama Yarvinson. Whisper lo escribe como le da la gana (Jarvinson,
-- Yarbinson, Yarvison...): se acepta cualquier variante cercana.
create or replace function fn_invoca_yarvinson(t text) returns boolean
language sql immutable as $$
  select coalesce(t, '') ~* '[yjh]+[aá]r?[vb]+[iy]n?s+[oó]n'
$$;

-- Llega del workflow "Reto · Voz" con la transcripción de Groq (o su error).
-- Devuelve las acciones: el '__agente' marcado como voz, o un aviso.
create or replace function fn_voz_transcrita(p jsonb) returns jsonb
language plpgsql as $$
declare
  yo participantes;
  chat bigint := (p ->> 'chat_id')::bigint;
  texto text := trim(coalesce(p -> 'stt' ->> 'text', ''));
  err text := p -> 'stt' -> 'error' ->> 'message';
  resp_a bigint := nullif(p ->> 'reply_to', '')::bigint;
begin
  select * into yo from participantes where id = (p ->> 'participante_id')::int;
  if yo.id is null then return '[]'::jsonb; end if;

  insert into uso_voz (participante_id, tipo, segundos, error)
  values (yo.id, 'stt', coalesce((p ->> 'segundos')::int, 0),
          coalesce(err, case when p -> 'stt' is null or p -> 'stt' ->> 'text' is null then left(coalesce(p ->> 'stt', 'sin respuesta'), 300) end));

  if err is not null or p -> 'stt' ->> 'text' is null then
    if p ->> 'modo' = 'grupo' then return '[]'::jsonb; end if;
    return jsonb_build_array(fn_send(chat, '🎙️ No pude escuchar esa nota ahora mismo. Escríbemelo, porfa.', null, resp_a));
  end if;
  -- En el grupo solo contesta si lo llaman por su nombre; el resto de notas se ignoran.
  if p ->> 'modo' = 'grupo' and not fn_invoca_yarvinson(texto) then
    return '[]'::jsonb;
  end if;
  if texto = '' then
    return jsonb_build_array(fn_send(chat, '🎙️ Esa nota llegó muda, parcero. ¿Me la repites?', null, resp_a));
  end if;

  return jsonb_build_array(fn_accion('__agente', jsonb_build_object(
    'chat_id', chat, 'texto', texto, 'participante', fn_nombre(yo), 'participante_id', yo.id,
    'telegram_user_id', yo.telegram_user_id, 'voz', true,
    'modo', p ->> 'modo', 'reply_to', p ->> 'reply_to')));
end $$;

-- La llama fn_agente_responder cuando la pregunta llegó por voz. Decide si la
-- respuesta sale hablada ('__tts') o, si es larga o se pasó del tope, como texto.
drop function if exists fn_voz_respuesta(participantes, bigint, text);
create or replace function fn_voz_respuesta(yo participantes, chat bigint, respuesta text, reply_to bigint default null)
returns jsonb
language plpgsql as $$
declare
  hablar text := fn_texto_hablable(respuesta);
  hoy_n int;
  mes_n int;
  ahora timestamp := now() at time zone 'America/Bogota';
begin
  if fn_cfg_txt('voz_activa') <> 'true' or fn_cfg_txt('voz_id') = '' or hablar = ''
     or length(hablar) > fn_cfg_txt('voz_max_caracteres')::int then
    return fn_send(chat, respuesta, null, reply_to);
  end if;

  select count(*) into hoy_n from uso_voz
   where participante_id = yo.id and tipo = 'tts' and error is null
     and (creado_en at time zone 'America/Bogota')::date = ahora::date;
  select coalesce(sum(caracteres), 0) into mes_n from uso_voz
   where tipo = 'tts' and error is null
     and date_trunc('month', creado_en at time zone 'America/Bogota') = date_trunc('month', ahora);
  if hoy_n >= fn_cfg_txt('voz_respuestas_dia')::int
     or mes_n + length(hablar) > fn_cfg_txt('voz_caracteres_mes')::int then
    return fn_send(chat, respuesta, null, reply_to);
  end if;

  -- Se registra al pedirla; si ElevenLabs falla, fn_voz_fallo marca el error.
  insert into uso_voz (participante_id, tipo, caracteres) values (yo.id, 'tts', length(hablar));
  return fn_accion('__tts', jsonb_build_object(
    'chat_id', chat, 'hablar', hablar, 'texto', respuesta, 'participante_id', yo.id, 'reply_to', reply_to,
    'voz_id', fn_cfg_txt('voz_id'), 'modelo', fn_cfg_txt('voz_modelo'),
    'ajustes', (select valor from config where clave = 'voz_ajustes')));
end $$;

-- ElevenLabs o el envío fallaron: no se cobra en el tope y sale el texto.
create or replace function fn_voz_fallo(p jsonb) returns jsonb
language plpgsql as $$
begin
  update uso_voz set error = left(coalesce(p ->> 'error', 'falló'), 300)
   where id = (select max(id) from uso_voz
                where participante_id = (p ->> 'participante_id')::int and tipo = 'tts' and error is null);
  return jsonb_build_array(fn_send((p ->> 'chat_id')::bigint, p ->> 'texto', null, nullif(p ->> 'reply_to', '')::bigint));
end $$;

-- ------------------------------------------------------------ /uso: consumo de los servicios

-- ext = { eleven: GET /v1/user/subscription, railway: respuesta GraphQL } tal como
-- las trae el workflow "Reto · Consumo"; si alguna falló, esa línea lo dice.
create or replace function fn_texto_consumo(pid int, ext jsonb) returns text
language plpgsql stable as $$
declare
  ahora timestamp := now() at time zone 'America/Bogota';
  el jsonb := ext -> 'eleven';
  cu jsonb := ext #> '{railway,data,project,workspace,customer}';
  v_hoy int; v_mes int; g_hoy int; g_mes int;
  ini timestamptz; fin timestamptz; usado numeric; proy numeric;
  t text;
begin
  select count(*) filter (where participante_id = pid and (creado_en at time zone 'America/Bogota')::date = ahora::date),
         coalesce(sum(caracteres), 0)
    into v_hoy, v_mes
    from uso_voz where tipo = 'tts' and error is null
     and date_trunc('month', creado_en at time zone 'America/Bogota') = date_trunc('month', ahora);
  select coalesce(sum(segundos) filter (where (creado_en at time zone 'America/Bogota')::date = ahora::date), 0),
         coalesce(sum(segundos), 0)
    into g_hoy, g_mes
    from uso_voz where tipo = 'stt'
     and date_trunc('month', creado_en at time zone 'America/Bogota') = date_trunc('month', ahora);

  t := '📊 <b>Consumo del bot</b>' || E'\n\n' || fn_texto_uso_ia(pid);

  t := t || E'\n\n🎙️ <b>ElevenLabs (voz)</b>'
         || E'\nTus respuestas habladas hoy: ' || v_hoy || ' de ' || fn_cfg_txt('voz_respuestas_dia')
         || E'\nEste mes (los tres): ' || fn_num(v_mes) || ' de ' || fn_num(fn_cfg_txt('voz_caracteres_mes')::numeric) || ' caracteres';
  if el ? 'character_count' then
    t := t || E'\nCuenta real: ' || fn_num((el ->> 'character_count')::numeric) || ' de '
           || fn_num((el ->> 'character_limit')::numeric) || ' créditos'
           || coalesce(', se renueva el ' || fn_dia_corto((to_timestamp((el ->> 'next_character_count_reset_unix')::bigint)
                                                         at time zone 'America/Bogota')::date), '');
  else
    t := t || E'\nCuenta real: sin acceso (la key necesita el permiso User → Read)';
  end if;

  t := t || E'\n\n👂 <b>Groq (transcripción, gratis)</b>'
         || E'\nHoy: ' || round(g_hoy / 60.0, 1) || ' de ' || (fn_cfg_txt('voz_groq_seg_dia')::int / 60) || ' min gratis'
         || E'\nEste mes: ' || round(g_mes / 60.0, 1) || ' min';

  t := t || E'\n\n🚂 <b>Railway (servidor)</b>';
  if cu ? 'currentUsage' then
    ini := (cu #>> '{billingPeriod,start}')::timestamptz;
    fin := (cu #>> '{billingPeriod,end}')::timestamptz;
    usado := (cu ->> 'currentUsage')::numeric;
    proy := usado / greatest(extract(epoch from now() - ini), 3600) * extract(epoch from fin - ini);
    t := t || E'\nCiclo ' || fn_dia_corto((ini at time zone 'America/Bogota')::date) || ' → '
           || fn_dia_corto((fin at time zone 'America/Bogota')::date)
           || E'\nVa: US$ ' || to_char(usado, 'FM990.00') || ' de ' || fn_cfg_txt('railway_incluido_usd') || ' incluidos'
           || E'\nProyección al cierre: US$ ' || to_char(proy, 'FM990.00')
           || case when proy > fn_cfg_txt('railway_incluido_usd')::numeric then ' ⚠️' else '' end;
  else
    t := t || E'\nSin datos (revisa la credencial "Railway" en n8n)';
  end if;
  return t;
end $$;

create or replace function fn_consumo(p jsonb) returns jsonb
language sql stable as $$
  select jsonb_build_array(fn_send((p ->> 'chat_id')::bigint, fn_texto_consumo((p ->> 'participante_id')::int, p)))
$$;

grant select, insert, update, delete on uso_voz to reto_app;
grant usage, select on sequence uso_voz_id_seq to reto_app;
grant execute on all functions in schema public to reto_app;
commit;
