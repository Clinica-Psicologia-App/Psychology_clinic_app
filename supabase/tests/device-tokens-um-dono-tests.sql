-- Token de push com um dono só (migration 20261203120000).
-- Exige a migration aplicada.
-- Stack local de teste apenas; tudo em uma transação que termina em ROLLBACK.
-- Dados fictícios.
-- A negação de EXECUTE é conferida só pelo catálogo: chamar função como papel
-- sem EXECUTE derruba o Postgres local.
-- Rodar: docker exec -i supabase_db_App_Clinica_Psicologia psql -U postgres -v ON_ERROR_STOP=1 < supabase/tests/device-tokens-um-dono-tests.sql
BEGIN;

CREATE TEMP TABLE _r (n serial, label text, ok boolean, got text);

CREATE FUNCTION pg_temp.eq(p_label text, p_got text, p_expected text) RETURNS void
LANGUAGE plpgsql AS $$
BEGIN
  INSERT INTO pg_temp._r (label, ok, got)
  VALUES (p_label, p_got IS NOT DISTINCT FROM p_expected, p_got);
END $$;

-- Roda um comando como um papel da API. Devolve 'ok:<linhas>' ou o SQLSTATE.
CREATE FUNCTION pg_temp.run_as(p_role text, p_uid uuid, p_sql text) RETURNS text
LANGUAGE plpgsql AS $$
DECLARE n bigint;
BEGIN
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', p_uid, 'role', p_role)::text, true);
  PERFORM set_config('request.jwt.claim.sub', COALESCE(p_uid::text, ''), true);
  BEGIN
    EXECUTE format('SET LOCAL ROLE %I', p_role);
    EXECUTE p_sql;
    GET DIAGNOSTICS n = ROW_COUNT;
    RESET ROLE;
    RETURN 'ok:' || n;
  EXCEPTION WHEN OTHERS THEN
    RETURN SQLSTATE;  -- o subbloco desfaz o comando e o SET ROLE
  END;
END $$;

CREATE TEMP TABLE _u (k text PRIMARY KEY, id uuid);
INSERT INTO _u VALUES
  ('a', 'dc000000-0000-4000-8000-0000000000a1'),
  ('b', 'dc000000-0000-4000-8000-0000000000a2'),
  ('c', 'dc000000-0000-4000-8000-0000000000a3');

CREATE FUNCTION pg_temp.uid(p_k text) RETURNS uuid LANGUAGE sql AS
  $$ SELECT id FROM pg_temp._u WHERE k = p_k $$;

-- O mesmo comando do app (upsert por profile_id,token via PostgREST).
-- p_owner é o dono declarado na linha; quem executa é p_k.
CREATE FUNCTION pg_temp.register(p_k text, p_token text, p_owner text DEFAULT NULL)
RETURNS text LANGUAGE sql AS $$
  SELECT pg_temp.run_as('authenticated', pg_temp.uid(p_k), format(
    'INSERT INTO public.device_tokens (profile_id, token, platform) VALUES (%L, %L, %L) '
    || 'ON CONFLICT (profile_id, token) DO UPDATE SET profile_id = EXCLUDED.profile_id, '
    || 'token = EXCLUDED.token, platform = EXCLUDED.platform',
    pg_temp.uid(COALESCE(p_owner, p_k)), p_token, 'android'))
$$;

-- Donos de um token, em ordem.
CREATE FUNCTION pg_temp.owners(p_token text) RETURNS text LANGUAGE sql AS $$
  SELECT COALESCE(string_agg(u.k, ',' ORDER BY u.k), 'nenhum')
  FROM public.device_tokens t JOIN pg_temp._u u ON u.id = t.profile_id
  WHERE t.token = p_token
$$;

INSERT INTO public.clinics (id, name) VALUES
  ('dc000000-0000-4000-8000-000000000001', 'Clinica Token Ficticia');

INSERT INTO auth.users (instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
  confirmation_token, recovery_token, email_change_token_new, email_change,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at)
SELECT '00000000-0000-0000-0000-000000000000', id, 'authenticated', 'authenticated',
  'token-' || k || '@esquemacore.test', crypt('TokenTeste2026!', gen_salt('bf')), now(), '', '', '', '',
  '{"provider":"email","providers":["email"]}'::jsonb, '{}'::jsonb, now(), now()
FROM _u;

INSERT INTO public.profiles (id, clinic_id, full_name, email, role, is_active)
SELECT id, 'dc000000-0000-4000-8000-000000000001', 'Pessoa Ficticia ' || k,
  'token-' || k || '@esquemacore.test', 'patient'::public.profile_role, true
FROM _u
ON CONFLICT (id) DO UPDATE SET clinic_id = EXCLUDED.clinic_id, role = EXCLUDED.role,
  is_active = EXCLUDED.is_active;

-- ---------------------------------------------------------------------------
-- A) Um token, um dono
-- ---------------------------------------------------------------------------
SELECT pg_temp.eq('A registra o aparelho', pg_temp.register('a', 'token-ficticio-1'), 'ok:1');
SELECT pg_temp.eq('A registra um segundo aparelho', pg_temp.register('a', 'token-ficticio-2'), 'ok:1');
SELECT pg_temp.eq('C registra o próprio', pg_temp.register('c', 'token-ficticio-3'), 'ok:1');

CREATE TEMP TABLE _first AS
  SELECT id, created_at FROM public.device_tokens WHERE token = 'token-ficticio-2';
SELECT pg_temp.eq('mesmo perfil de novo: aceito', pg_temp.register('a', 'token-ficticio-2'), 'ok:1');
SELECT pg_temp.eq('mesmo perfil de novo: uma linha só, a mesma',
  (SELECT count(*)::text || ' ' || bool_and(t.id = f.id AND t.created_at = f.created_at)::text
     FROM public.device_tokens t, _first f WHERE t.token = 'token-ficticio-2'),
  '1 true');

SELECT pg_temp.eq('B registra o aparelho que era de A', pg_temp.register('b', 'token-ficticio-1'), 'ok:1');
SELECT pg_temp.eq('o token passa a ser só de B', pg_temp.owners('token-ficticio-1'), 'b');
SELECT pg_temp.eq('o outro aparelho de A fica', pg_temp.owners('token-ficticio-2'), 'a');
SELECT pg_temp.eq('o aparelho de C fica', pg_temp.owners('token-ficticio-3'), 'c');
SELECT pg_temp.eq('A volta ao aparelho', pg_temp.register('a', 'token-ficticio-1'), 'ok:1');
SELECT pg_temp.eq('o token volta a ser só de A', pg_temp.owners('token-ficticio-1'), 'a');

-- Troca do token de uma linha própria (UPDATE OF token) também tem um dono só.
SELECT pg_temp.eq('C troca a própria linha para o token 2',
  pg_temp.run_as('authenticated', pg_temp.uid('c'),
    $q$UPDATE public.device_tokens SET token = 'token-ficticio-2' WHERE token = 'token-ficticio-3'$q$),
  'ok:1');
SELECT pg_temp.eq('depois do UPDATE: só C no token 2', pg_temp.owners('token-ficticio-2'), 'c');

-- Pelo servidor (service_role) vale o mesmo.
SELECT pg_temp.eq('service_role grava o token 2 para B',
  pg_temp.run_as('service_role', NULL, format(
    'INSERT INTO public.device_tokens (profile_id, token, platform) VALUES (%L, %L, %L)',
    pg_temp.uid('b'), 'token-ficticio-2', 'ios')),
  'ok:1');
SELECT pg_temp.eq('depois: só B no token 2', pg_temp.owners('token-ficticio-2'), 'b');

-- ---------------------------------------------------------------------------
-- A2) Formato de push: o APK antigo não informa; o novo grava 2
-- ---------------------------------------------------------------------------
CREATE FUNCTION pg_temp.format_of(p_token text) RETURNS text LANGUAGE sql AS $$
  SELECT COALESCE(string_agg(COALESCE(push_format::text, 'nulo'), ','), 'sem linha')
  FROM public.device_tokens WHERE token = p_token
$$;

CREATE FUNCTION pg_temp.register_new(p_k text, p_token text)
RETURNS text LANGUAGE sql AS $$
  SELECT pg_temp.run_as('authenticated', pg_temp.uid(p_k), format(
    'INSERT INTO public.device_tokens (profile_id, token, platform, push_format) '
    || 'VALUES (%L, %L, %L, 2) '
    || 'ON CONFLICT (profile_id, token) DO UPDATE SET profile_id = EXCLUDED.profile_id, '
    || 'token = EXCLUDED.token, platform = EXCLUDED.platform, push_format = EXCLUDED.push_format',
    pg_temp.uid(p_k), p_token, 'android'))
$$;

SELECT pg_temp.eq('APK antigo registra: sem formato',
  pg_temp.register('a', 'token-ficticio-f'), 'ok:1');
SELECT pg_temp.eq('formato do antigo é nulo', pg_temp.format_of('token-ficticio-f'), 'nulo');
SELECT pg_temp.eq('APK antigo repete o upsert', pg_temp.register('a', 'token-ficticio-f'), 'ok:1');
SELECT pg_temp.eq('APK novo no mesmo aparelho', pg_temp.register_new('a', 'token-ficticio-f'), 'ok:1');
SELECT pg_temp.eq('passa a formato 2', pg_temp.format_of('token-ficticio-f'), '2');
SELECT pg_temp.eq('APK novo repete o upsert', pg_temp.register_new('a', 'token-ficticio-f'), 'ok:1');
SELECT pg_temp.eq('outra conta, APK antigo, mesmo aparelho',
  pg_temp.register('b', 'token-ficticio-f'), 'ok:1');
SELECT pg_temp.eq('linha nova: um dono e formato nulo',
  pg_temp.owners('token-ficticio-f') || ' ' || pg_temp.format_of('token-ficticio-f'), 'b nulo');
SELECT pg_temp.eq('coluna: smallint, aceita nulo, sem padrão',
  (SELECT data_type || ' ' || is_nullable || ' ' || COALESCE(column_default, 'sem padrão')
     FROM information_schema.columns
    WHERE table_schema = 'public' AND table_name = 'device_tokens' AND column_name = 'push_format'),
  'smallint YES sem padrão');

-- ---------------------------------------------------------------------------
-- B) RLS continua valendo
-- ---------------------------------------------------------------------------
SELECT pg_temp.eq('B não lê a linha de A',
  pg_temp.run_as('authenticated', pg_temp.uid('b'),
    $q$SELECT 1 FROM public.device_tokens WHERE token = 'token-ficticio-1'$q$),
  'ok:0');
SELECT pg_temp.eq('B não apaga a linha de A',
  pg_temp.run_as('authenticated', pg_temp.uid('b'),
    $q$DELETE FROM public.device_tokens WHERE token = 'token-ficticio-1'$q$),
  'ok:0');
SELECT pg_temp.eq('B não altera a linha de A',
  pg_temp.run_as('authenticated', pg_temp.uid('b'),
    $q$UPDATE public.device_tokens SET platform = 'web' WHERE token = 'token-ficticio-1'$q$),
  'ok:0');
-- O trigger roda antes da conferência da policy: a recusa desfaz tudo.
SELECT pg_temp.eq('B não registra em nome de C',
  pg_temp.register('b', 'token-ficticio-1', 'c'), '42501');
SELECT pg_temp.eq('a recusa não apagou a linha de A', pg_temp.owners('token-ficticio-1'), 'a');
SELECT pg_temp.eq('sem sessão: anon não grava',
  pg_temp.run_as('anon', NULL, format(
    'INSERT INTO public.device_tokens (profile_id, token, platform) VALUES (%L, %L, %L)',
    pg_temp.uid('c'), 'token-ficticio-1', 'web')),
  '42501');
SELECT pg_temp.eq('anon não apagou nada', pg_temp.owners('token-ficticio-1'), 'a');

-- ---------------------------------------------------------------------------
-- C) Catálogo
-- ---------------------------------------------------------------------------
SELECT pg_temp.eq('função: definer e search_path',
  (SELECT prorettype::regtype || ' ' || prosecdef || ' ' || array_to_string(proconfig, ';')
     FROM pg_proc WHERE oid = to_regprocedure('public.device_tokens_single_owner()')),
  'trigger true search_path=public, pg_temp');
SELECT pg_temp.eq('grants: ' || r || ' sem EXECUTE',
  COALESCE(has_function_privilege(r, to_regprocedure('public.device_tokens_single_owner()'), 'EXECUTE')::text, 'sem função'),
  'false')
FROM unnest(ARRAY['anon', 'authenticated']) r;
SELECT pg_temp.eq('grants: PUBLIC sem EXECUTE',
  (SELECT count(*)::text FROM pg_proc f, aclexplode(COALESCE(f.proacl, acldefault('f', f.proowner))) a
    WHERE f.oid = to_regprocedure('public.device_tokens_single_owner()') AND a.grantee = 0),
  '0');
SELECT pg_temp.eq('trigger: antes de inserir ou trocar token/perfil',
  (SELECT pg_get_triggerdef(oid) FROM pg_trigger
    WHERE tgrelid = 'public.device_tokens'::regclass AND tgname = 'device_tokens_single_owner'),
  'CREATE TRIGGER device_tokens_single_owner BEFORE INSERT OR UPDATE OF token, profile_id ON public.device_tokens FOR EACH ROW EXECUTE FUNCTION device_tokens_single_owner()');
SELECT pg_temp.eq('índice único por token',
  (SELECT count(*)::text FROM pg_index i
    WHERE i.indrelid = 'public.device_tokens'::regclass AND i.indisunique AND i.indnatts = 1
      AND pg_get_indexdef(i.indexrelid, 1, true) = 'token'),
  '1');
SELECT pg_temp.eq('policy: só a do dono',
  (SELECT string_agg(policyname || ':' || cmd, ',' ORDER BY policyname) FROM pg_policies
    WHERE schemaname = 'public' AND tablename = 'device_tokens'),
  'device_tokens_owner_all:ALL');
SELECT pg_temp.eq('RLS ligada',
  (SELECT relrowsecurity::text FROM pg_class WHERE oid = 'public.device_tokens'::regclass), 'true');

-- ---------------------------------------------------------------------------
-- Resultado
-- ---------------------------------------------------------------------------
DO $$
DECLARE f record; v_total int; v_fail int;
BEGIN
  SELECT count(*), count(*) FILTER (WHERE NOT ok) INTO v_total, v_fail FROM pg_temp._r;
  FOR f IN SELECT label, got FROM pg_temp._r WHERE NOT ok ORDER BY n LOOP
    RAISE NOTICE 'FALHA: % (obtido: %)', f.label, f.got;
  END LOOP;
  IF v_fail > 0 THEN
    RAISE EXCEPTION 'token com um dono: % de % verificações falharam', v_fail, v_total;
  END IF;
  RAISE NOTICE 'token com um dono: % verificações ok', v_total;
END $$;

ROLLBACK;
