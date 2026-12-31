-- PROJECT VANGUARD: ZERO PROTOCOL — Esquema Supabase (Profiles + Leaderboard + RLS + Anti-Cheat RPC + Recompensa Email OTP)
-- Migraciones aplicadas:
--   1. init_vanguard_profiles_and_leaderboard
--   2. add_optional_email_verification_reward

create table if not exists public.profiles (
  user_id uuid primary key references auth.users (id) on delete cascade,
  callsign text not null unique constraint chk_profiles_callsign check (callsign ~ '^[A-Za-z0-9_-]{3,16}$'),
  profile_json jsonb not null default '{}'::jsonb constraint chk_profiles_payload_size check (pg_column_size(profile_json) <= 65536),
  schema_version integer not null default 1 check (schema_version >= 1),
  verified_email text,
  email_verified_at timestamptz,
  email_reward_claimed boolean not null default false,
  email_reward_code text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.leaderboard_entries (
  id bigint generated always as identity primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  board_key text not null check (board_key in ('zone_control', 'horde')),
  callsign text not null check (callsign ~ '^[A-Za-z0-9_-]{3,16}$'),
  operator_id text not null check (operator_id in ('vektor', 'bastion', 'wraith', 'volt')),
  score integer not null default 0 check (score >= 0),
  wins integer not null default 0 check (wins >= 0),
  best_wave integer not null default 0 check (best_wave between 0 and 20),
  kills integer not null default 0 check (kills >= 0),
  updated_at timestamptz not null default now(),
  constraint uq_leaderboard_user_board unique (user_id, board_key)
);

create index if not exists idx_leaderboard_board_score
  on public.leaderboard_entries (board_key, score desc, updated_at asc);

-- 1. Activar Row Level Security estricto en todas las tablas del esquema public
alter table public.profiles enable row level security;
alter table public.leaderboard_entries enable row level security;

-- 2. Permisos explícitos de Data API (principio de mínimo privilegio + protección por columna)
grant usage on schema public to anon, authenticated;
revoke all on public.profiles from anon, authenticated;
grant select, insert on public.profiles to authenticated;
grant update (callsign, profile_json, schema_version, updated_at) on public.profiles to authenticated;

revoke all on public.leaderboard_entries from anon, authenticated;
grant select on public.leaderboard_entries to anon, authenticated;

-- 3. Políticas RLS para profiles (cada jugador solo lee y modifica su propio perfil)
create policy "profiles_select_own"
  on public.profiles for select
  to authenticated
  using ((select auth.uid()) = user_id);

create policy "profiles_insert_own"
  on public.profiles for insert
  to authenticated
  with check ((select auth.uid()) = user_id);

create policy "profiles_update_own"
  on public.profiles for update
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

-- 4. Políticas RLS para leaderboard_entries (lectura pública, escritura bloqueada salvo RPC validada)
create policy "leaderboard_select_public"
  on public.leaderboard_entries for select
  to anon, authenticated
  using (true);

-- 5. RPC SECURITY INVOKER para guardar/actualizar perfil respetando RLS
create or replace function public.upsert_player_profile(
  p_callsign text,
  p_profile_json jsonb,
  p_schema_version integer default 1
)
returns jsonb
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_uid uuid := (select auth.uid());
  v_clean_callsign text := btrim(coalesce(p_callsign, ''));
  v_saved public.profiles;
begin
  if v_uid is null then
    raise exception 'Authentication required';
  end if;

  if v_clean_callsign !~ '^[A-Za-z0-9_-]{3,16}$' then
    raise exception 'Invalid callsign format';
  end if;

  if p_profile_json is null or pg_column_size(p_profile_json) > 65536 then
    raise exception 'Profile payload exceeds 64 KB limit';
  end if;

  insert into public.profiles (user_id, callsign, profile_json, schema_version, updated_at)
  values (v_uid, v_clean_callsign, p_profile_json, greatest(1, coalesce(p_schema_version, 1)), now())
  on conflict (user_id) do update
    set callsign = excluded.callsign,
        profile_json = excluded.profile_json,
        schema_version = excluded.schema_version,
        updated_at = now()
  returning * into v_saved;

  return jsonb_build_object(
    'user_id', v_saved.user_id,
    'callsign', v_saved.callsign,
    'schema_version', v_saved.schema_version,
    'updated_at', v_saved.updated_at
  );
end;
$$;

revoke all on function public.upsert_player_profile(text, jsonb, integer) from public, anon;
grant execute on function public.upsert_player_profile(text, jsonb, integer) to authenticated;

-- 6. RPC Anti-Trampa para enviar resultado de partida al Leaderboard (cálculo server-side + topes + rate-limit)
create or replace function public.submit_match_score(
  p_board_key text,
  p_operator_id text,
  p_won boolean,
  p_kills integer,
  p_objective_seconds integer,
  p_horde_wave integer
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := (select auth.uid());
  v_callsign text;
  v_board text := case when p_board_key = 'horde' then 'horde' else 'zone_control' end;
  v_op text := case when p_operator_id in ('vektor', 'bastion', 'wraith', 'volt') then p_operator_id else 'vektor' end;
  v_kills integer := greatest(0, least(coalesce(p_kills, 0), 80));
  v_obj integer := greatest(0, least(coalesce(p_objective_seconds, 0), 900));
  v_wave integer := greatest(0, least(coalesce(p_horde_wave, 0), 20));
  v_match_score integer;
  v_last_update timestamptz;
  v_row public.leaderboard_entries;
begin
  if v_uid is null then
    raise exception 'Authentication required';
  end if;

  select pr.callsign into v_callsign
  from public.profiles pr
  where pr.user_id = v_uid;

  if v_callsign is null then
    raise exception 'Profile must be registered before submitting scores';
  end if;

  -- Rate-limit anti-spam: mínimo 20 s entre envíos por tablero
  select le.updated_at into v_last_update
  from public.leaderboard_entries le
  where le.user_id = v_uid and le.board_key = v_board;

  if v_last_update is not null and (now() - v_last_update) < interval '20 seconds' then
    raise exception 'Rate limit: wait 20 seconds between match submissions';
  end if;

  if v_board = 'horde' then
    v_match_score := (v_wave * 500) + (v_kills * 35);
  else
    v_match_score := (case when coalesce(p_won, false) then 600 else 180 end) + (v_kills * 40) + (v_obj * 5);
  end if;

  insert into public.leaderboard_entries (
    user_id, board_key, callsign, operator_id, score, wins, best_wave, kills, updated_at
  )
  values (
    v_uid,
    v_board,
    v_callsign,
    v_op,
    v_match_score,
    case when v_board = 'zone_control' and coalesce(p_won, false) then 1 else 0 end,
    case when v_board = 'horde' then v_wave else 0 end,
    v_kills,
    now()
  )
  on conflict (user_id, board_key) do update
    set callsign = v_callsign,
        operator_id = v_op,
        kills = public.leaderboard_entries.kills + v_kills,
        wins = public.leaderboard_entries.wins + (case when v_board = 'zone_control' and coalesce(p_won, false) then 1 else 0 end),
        best_wave = case when v_board = 'horde' then greatest(public.leaderboard_entries.best_wave, v_wave) else public.leaderboard_entries.best_wave end,
        score = case when v_board = 'horde' then greatest(public.leaderboard_entries.score, v_match_score) else public.leaderboard_entries.score + v_match_score end,
        updated_at = now()
  returning * into v_row;

  return jsonb_build_object(
    'board_key', v_row.board_key,
    'callsign', v_row.callsign,
    'score', v_row.score,
    'wins', v_row.wins,
    'best_wave', v_row.best_wave,
    'kills', v_row.kills
  );
end;
$$;

revoke all on function public.submit_match_score(text, text, boolean, integer, integer, integer) from public, anon;
grant execute on function public.submit_match_score(text, text, boolean, integer, integer, integer) to authenticated;

-- 7. RPC autoritativa para reclamar 1 agente gratis (o +1200 Créditos) tras verificar correo real por OTP
create or replace function public.claim_verified_email_reward()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := (select auth.uid());
  v_jwt jsonb := coalesce((select auth.jwt()), '{}'::jsonb);
  v_has_otp boolean := false;
  v_email text;
  v_created_at timestamptz;
  v_confirmed_at timestamptz;
  v_confirmed_by_link boolean := false;
  v_profile public.profiles;
  v_unlocked text[];
  v_candidates text[] := array[]::text[];
  v_op text;
  v_picked text := '';
  v_reward_type text := 'operator';
  v_new_json jsonb;
  v_credits integer;
begin
  if v_uid is null then
    raise exception 'Authentication required';
  end if;

  select u.email, u.created_at, u.email_confirmed_at
  into v_email, v_created_at, v_confirmed_at
  from auth.users u
  where u.id = v_uid;

  if v_email is null or position('@' in v_email) < 2 or lower(v_email) like '%@vanguard.game' then
    raise exception 'Real email address required before claiming reward';
  end if;

  -- Prueba 1: verificación por código OTP en el juego (JWT amr = otp / email_change).
  select exists (
    select 1
    from jsonb_array_elements(coalesce(v_jwt -> 'amr', '[]'::jsonb)) as elem
    where elem ->> 'method' in ('otp', 'email_change')
  ) into v_has_otp;

  -- Prueba 2: confirmación real mediante clic en el enlace enviado al correo (> 2 s tras crear cuenta).
  v_confirmed_by_link := (
    v_confirmed_at is not null
    and v_created_at is not null
    and v_confirmed_at > (v_created_at + interval '2 seconds')
  );

  if not v_has_otp and not v_confirmed_by_link then
    raise exception 'Email OTP or confirmation link verification required';
  end if;

  select * into v_profile
  from public.profiles p
  where p.user_id = v_uid
  for update;

  if v_profile.user_id is null then
    raise exception 'Profile not found';
  end if;

  if v_profile.email_reward_claimed then
    return jsonb_build_object(
      'ok', true,
      'already_claimed', true,
      'verified_email', v_profile.verified_email,
      'reward_code', v_profile.email_reward_code,
      'profile_json', v_profile.profile_json
    );
  end if;

  select coalesce(array_agg(val), array[]::text[])
  into v_unlocked
  from jsonb_array_elements_text(coalesce(v_profile.profile_json -> 'unlocked_operators', '["vektor","bastion"]'::jsonb)) as val;

  foreach v_op in array array['wraith', 'volt'] loop
    if not (v_op = any(v_unlocked)) then
      v_candidates := array_append(v_candidates, v_op);
    end if;
  end loop;

  v_new_json := coalesce(v_profile.profile_json, '{}'::jsonb);

  if array_length(v_candidates, 1) is not null and array_length(v_candidates, 1) > 0 then
    v_picked := v_candidates[1 + floor(random() * array_length(v_candidates, 1))::integer];
    v_unlocked := array_append(v_unlocked, v_picked);
    v_new_json := jsonb_set(v_new_json, '{unlocked_operators}', to_jsonb(v_unlocked), true);
    v_reward_type := 'operator';
  else
    v_credits := coalesce((v_new_json ->> 'credits')::integer, 0) + 1200;
    v_new_json := jsonb_set(v_new_json, '{credits}', to_jsonb(v_credits), true);
    v_picked := 'credits_1200';
    v_reward_type := 'credits';
  end if;

  update public.profiles
  set verified_email = lower(v_email),
      email_verified_at = now(),
      email_reward_claimed = true,
      email_reward_code = v_picked,
      profile_json = v_new_json,
      updated_at = now()
  where user_id = v_uid
  returning * into v_profile;

  return jsonb_build_object(
    'ok', true,
    'already_claimed', false,
    'verified_email', v_profile.verified_email,
    'reward_type', v_reward_type,
    'reward_code', v_picked,
    'profile_json', v_profile.profile_json
  );
end;
$$;

revoke all on function public.claim_verified_email_reward() from public, anon;
grant execute on function public.claim_verified_email_reward() to authenticated;


-- ===========================================================================
-- 5. SALAS MULTIJUGADOR ONLINE GLOBALES (MC3/MC4 Listen Server + Realtime Relay)
-- ===========================================================================
CREATE TABLE IF NOT EXISTS public.online_rooms (
    room_code text PRIMARY KEY CHECK (room_code ~ '^[A-Z0-9-]{4,12}$'),
    host_user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    host_callsign text NOT NULL CHECK (char_length(host_callsign) BETWEEN 2 AND 20),
    room_name text NOT NULL CHECK (char_length(room_name) BETWEEN 2 AND 32),
    mode text NOT NULL DEFAULT 'zone_control' CHECK (mode IN ('zone_control', 'horde')),
    map_id text NOT NULL DEFAULT 'arena_sector_01' CHECK (map_id IN ('arena_sector_01', 'arena_sector_02')),
    difficulty integer NOT NULL DEFAULT 1 CHECK (difficulty BETWEEN 0 AND 2),
    player_count integer NOT NULL DEFAULT 1 CHECK (player_count BETWEEN 1 AND 8),
    max_players integer NOT NULL DEFAULT 8 CHECK (max_players BETWEEN 2 AND 8),
    status text NOT NULL DEFAULT 'lobby' CHECK (status IN ('lobby', 'in_match', 'closed')),
    last_heartbeat timestamptz NOT NULL DEFAULT now(),
    created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_online_rooms_active
    ON public.online_rooms (status, last_heartbeat DESC)
    WHERE status IN ('lobby', 'in_match');

CREATE INDEX IF NOT EXISTS idx_online_rooms_host_user
    ON public.online_rooms (host_user_id);

ALTER TABLE public.online_rooms ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "online_rooms_select_active" ON public.online_rooms;
CREATE POLICY "online_rooms_select_active"
    ON public.online_rooms FOR SELECT
    TO anon, authenticated
    USING (status IN ('lobby', 'in_match') AND last_heartbeat > (now() - interval '45 seconds'));

DROP POLICY IF EXISTS "online_rooms_insert_own" ON public.online_rooms;
CREATE POLICY "online_rooms_insert_own"
    ON public.online_rooms FOR INSERT
    TO authenticated
    WITH CHECK ((SELECT auth.uid()) = host_user_id);

DROP POLICY IF EXISTS "online_rooms_update_own" ON public.online_rooms;
CREATE POLICY "online_rooms_update_own"
    ON public.online_rooms FOR UPDATE
    TO authenticated
    USING ((SELECT auth.uid()) = host_user_id)
    WITH CHECK ((SELECT auth.uid()) = host_user_id);

DROP POLICY IF EXISTS "online_rooms_delete_own" ON public.online_rooms;
CREATE POLICY "online_rooms_delete_own"
    ON public.online_rooms FOR DELETE
    TO authenticated
    USING ((SELECT auth.uid()) = host_user_id);

CREATE OR REPLACE FUNCTION public.upsert_online_room(
    p_room_code text,
    p_host_callsign text,
    p_room_name text,
    p_mode text,
    p_map_id text,
    p_difficulty integer,
    p_player_count integer,
    p_status text DEFAULT 'lobby'
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_uid uuid := auth.uid();
    v_code text := upper(trim(coalesce(p_room_code, '')));
    v_callsign text := left(trim(coalesce(p_host_callsign, 'Vanguard')), 20);
    v_room text := left(trim(coalesce(p_room_name, 'Sala Online')), 32);
    v_mode text := CASE WHEN p_mode = 'horde' THEN 'horde' ELSE 'zone_control' END;
    v_map text := CASE WHEN p_map_id = 'arena_sector_02' THEN 'arena_sector_02' ELSE 'arena_sector_01' END;
    v_diff integer := LEAST(GREATEST(coalesce(p_difficulty, 1), 0), 2);
    v_players integer := LEAST(GREATEST(coalesce(p_player_count, 1), 1), 8);
    v_status text := CASE WHEN p_status IN ('lobby', 'in_match', 'closed') THEN p_status ELSE 'lobby' END;
BEGIN
    IF v_uid IS NULL THEN
        RETURN jsonb_build_object('ok', false, 'message', 'Inicia sesión en Supabase para abrir una sala Online.');
    END IF;
    IF v_code !~ '^[A-Z0-9-]{4,12}$' THEN
        RETURN jsonb_build_object('ok', false, 'message', 'Código de sala inválido.');
    END IF;

    DELETE FROM public.online_rooms
    WHERE last_heartbeat < (now() - interval '5 minutes') OR status = 'closed';

    DELETE FROM public.online_rooms
    WHERE host_user_id = v_uid AND room_code <> v_code;

    IF v_status = 'closed' THEN
        DELETE FROM public.online_rooms WHERE room_code = v_code AND host_user_id = v_uid;
        RETURN jsonb_build_object('ok', true, 'status', 'closed');
    END IF;

    INSERT INTO public.online_rooms (
        room_code, host_user_id, host_callsign, room_name,
        mode, map_id, difficulty, player_count, max_players, status, last_heartbeat
    )
    VALUES (
        v_code, v_uid, v_callsign, v_room,
        v_mode, v_map, v_diff, v_players, 8, v_status, now()
    )
    ON CONFLICT (room_code) DO UPDATE
    SET host_callsign = EXCLUDED.host_callsign,
        room_name = EXCLUDED.room_name,
        mode = EXCLUDED.mode,
        map_id = EXCLUDED.map_id,
        difficulty = EXCLUDED.difficulty,
        player_count = EXCLUDED.player_count,
        status = EXCLUDED.status,
        last_heartbeat = now()
    WHERE public.online_rooms.host_user_id = v_uid;

    RETURN jsonb_build_object('ok', true, 'room_code', v_code, 'status', v_status);
END;
$$;

REVOKE ALL ON FUNCTION public.upsert_online_room(text, text, text, text, text, integer, integer, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.upsert_online_room(text, text, text, text, text, integer, integer, text) TO authenticated;
