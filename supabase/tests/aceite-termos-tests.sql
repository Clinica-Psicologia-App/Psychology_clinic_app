-- Aceite dos Termos no acesso direto (migration 20261201120000).
-- RPCs accept_current_legal_documents / has_accepted_legal_documents, versões
-- vigentes fixas no servidor e legal_consents só para leitura pelo cliente.
-- Exige a migration aplicada.
-- Stack local de teste apenas; tudo em uma transação que termina em ROLLBACK.
-- Dados fictícios.
-- A negação de EXECUTE é conferida só pelo catálogo: chamar função como papel
-- sem EXECUTE derruba o Postgres local.
-- Rodar: docker exec -i supabase_db_App_Clinica_Psicologia psql -U postgres -v ON_ERROR_STOP=1 < supabase/tests/aceite-termos-tests.sql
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

CREATE TEMP TABLE _u (k text PRIMARY KEY, id uuid, clinic uuid, role text, active boolean);
INSERT INTO _u VALUES
  ('pat',      'ac000000-0000-4000-8000-0000000000a1', 'ac000000-0000-4000-8000-000000000001', 'patient', true),
  ('outro',    'ac000000-0000-4000-8000-0000000000a2', 'ac000000-0000-4000-8000-000000000001', 'patient', true),
  ('psy',      'ac000000-0000-4000-8000-0000000000a3', 'ac000000-0000-4000-8000-000000000001', 'psychologist', true),
  ('plat',     'ac000000-0000-4000-8000-0000000000a4', 'ac000000-0000-4000-8000-000000000002', 'platform_admin', true),
  ('convite',  'ac000000-0000-4000-8000-0000000000a5', 'ac000000-0000-4000-8000-000000000001', 'patient', true),
  ('metade',   'ac000000-0000-4000-8000-0000000000a6', 'ac000000-0000-4000-8000-000000000001', 'patient', true),
  ('inativo',  'ac000000-0000-4000-8000-0000000000a7', 'ac000000-0000-4000-8000-000000000001', 'patient', false),
  ('semperfil','ac000000-0000-4000-8000-0000000000a8', 'ac000000-0000-4000-8000-000000000001', 'patient', true);

CREATE FUNCTION pg_temp.uid(p_k text) RETURNS uuid LANGUAGE sql AS
  $$ SELECT id FROM pg_temp._u WHERE k = p_k $$;

-- Resultado de has_accepted_legal_documents visto pelo próprio usuário.
CREATE FUNCTION pg_temp.has(p_k text, p_terms text, p_privacy text) RETURNS text
LANGUAGE plpgsql AS $$
DECLARE v boolean; v_uid uuid := pg_temp.uid(p_k);
BEGIN
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_uid, 'role', 'authenticated')::text, true);
  PERFORM set_config('request.jwt.claim.sub', COALESCE(v_uid::text, ''), true);
  SET LOCAL ROLE authenticated;
  v := public.has_accepted_legal_documents(p_terms, p_privacy);
  RESET ROLE;
  RETURN COALESCE(v::text, 'nulo');
END $$;

CREATE FUNCTION pg_temp.accept(p_k text, p_terms text, p_privacy text) RETURNS text
LANGUAGE sql AS $$
  SELECT pg_temp.run_as('authenticated', pg_temp.uid(p_k),
    format('SELECT public.accept_current_legal_documents(%L, %L)', p_terms, p_privacy))
$$;

-- Aceites de uma pessoa: tipo:versão:origem, em ordem.
CREATE FUNCTION pg_temp.rows_of(p_k text) RETURNS text LANGUAGE sql AS $$
  SELECT COALESCE(string_agg(document_type || ':' || document_version || ':' || source, ','
                             ORDER BY document_type, document_version), 'nenhum')
  FROM public.legal_consents WHERE profile_id = pg_temp.uid(p_k)
$$;

-- ---------------------------------------------------------------------------
-- Dados fictícios
-- ---------------------------------------------------------------------------
INSERT INTO public.clinics (id, name) VALUES
  ('ac000000-0000-4000-8000-000000000001', 'Clinica Aceite A'),
  ('ac000000-0000-4000-8000-000000000002', 'Clinica Aceite B');

INSERT INTO auth.users (instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
  confirmation_token, recovery_token, email_change_token_new, email_change,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at)
SELECT '00000000-0000-0000-0000-000000000000', id, 'authenticated', 'authenticated',
  'aceite-' || k || '@esquemacore.test', crypt('AceiteTeste2026!', gen_salt('bf')), now(), '', '', '', '',
  '{"provider":"email","providers":["email"]}'::jsonb, '{}'::jsonb, now(), now()
FROM _u;

INSERT INTO public.profiles (id, clinic_id, full_name, email, role, is_active)
SELECT id, clinic, 'Pessoa Ficticia ' || k, 'aceite-' || k || '@esquemacore.test',
  role::public.profile_role, active
FROM _u WHERE k <> 'semperfil'
ON CONFLICT (id) DO UPDATE SET clinic_id = EXCLUDED.clinic_id, role = EXCLUDED.role,
  is_active = EXCLUDED.is_active;
DELETE FROM public.profiles WHERE id = pg_temp.uid('semperfil');

-- ---------------------------------------------------------------------------
-- A) Catálogo
-- ---------------------------------------------------------------------------
SELECT pg_temp.eq('funções: assinaturas, retorno, definer e search_path',
  (SELECT string_agg(proname || '(' || pg_get_function_identity_arguments(oid) || ') '
            || prorettype::regtype || ' ' || prosecdef || ' ' || array_to_string(proconfig, ';'),
          ' | ' ORDER BY proname)
     FROM pg_proc WHERE pronamespace = 'public'::regnamespace
      AND proname IN ('accept_current_legal_documents', 'has_accepted_legal_documents')),
  'accept_current_legal_documents(p_terms_version text, p_privacy_version text) void true search_path=public, pg_temp'
  || ' | has_accepted_legal_documents(p_terms_version text, p_privacy_version text) boolean true search_path=public, pg_temp');

SELECT pg_temp.eq('grants: EXECUTE de ' || f.proname,
  (SELECT string_agg(g, ',' ORDER BY g) FROM (
     SELECT CASE WHEN a.grantee = 0 THEN 'PUBLIC' ELSE a.grantee::regrole::text END AS g
     FROM aclexplode(f.proacl) a
     WHERE a.privilege_type = 'EXECUTE' AND a.grantee <> f.proowner) x),
  'authenticated')
FROM pg_proc f
WHERE f.pronamespace = 'public'::regnamespace
  AND f.proname IN ('accept_current_legal_documents', 'has_accepted_legal_documents');

SELECT pg_temp.eq('grants: ' || r || ' executa ' || fn,
  has_function_privilege(r, 'public.' || fn || '(text, text)', 'EXECUTE')::text,
  (r = 'authenticated')::text)
FROM unnest(ARRAY['anon', 'authenticated', 'service_role']) r,
     unnest(ARRAY['accept_current_legal_documents', 'has_accepted_legal_documents']) fn;

SELECT pg_temp.eq('policies: só a de leitura',
  (SELECT string_agg(policyname || ':' || cmd, ',' ORDER BY policyname) FROM pg_policies
    WHERE schemaname = 'public' AND tablename = 'legal_consents'),
  'legal_consents_select_own_or_admin:SELECT');

SELECT pg_temp.eq('grants: anon/authenticated/PUBLIC',
  (SELECT string_agg(g || '=' || privilege_type, ',' ORDER BY g, privilege_type) FROM (
     SELECT CASE WHEN a.grantee = 0 THEN 'PUBLIC' ELSE a.grantee::regrole::text END AS g, a.privilege_type
     FROM pg_class c, aclexplode(c.relacl) a
     WHERE c.oid = 'public.legal_consents'::regclass) x
   WHERE g IN ('anon', 'authenticated', 'PUBLIC')),
  'authenticated=SELECT');
SELECT pg_temp.eq('grants: ' || r || ' sem ' || p,
  has_table_privilege(r, 'public.legal_consents', p)::text, 'false')
FROM unnest(ARRAY['anon', 'authenticated']) r,
     unnest(ARRAY['INSERT', 'UPDATE', 'DELETE', 'TRUNCATE', 'TRIGGER', 'REFERENCES']) p;
SELECT pg_temp.eq('grants: nenhum privilégio de coluna',
  (SELECT count(*)::text FROM pg_attribute
    WHERE attrelid = 'public.legal_consents'::regclass AND attacl IS NOT NULL), '0');
SELECT pg_temp.eq('grants: anon sem SELECT',
  has_table_privilege('anon', 'public.legal_consents', 'SELECT')::text, 'false');
SELECT pg_temp.eq('grants: authenticated mantém SELECT',
  has_table_privilege('authenticated', 'public.legal_consents', 'SELECT')::text, 'true');
SELECT pg_temp.eq('grants: service_role mantém ' || p,
  has_table_privilege('service_role', 'public.legal_consents', p)::text, 'true')
FROM unnest(ARRAY['SELECT', 'INSERT', 'UPDATE', 'DELETE']) p;

SELECT pg_temp.eq('versões vigentes (iguais às do app)',
  (SELECT terms || ' ' || privacy FROM public.current_legal_versions()), '2026-06-15 2026-06-15');
SELECT pg_temp.eq('current_legal_versions: immutable, invoker e search_path',
  (SELECT provolatile::text || ' ' || prosecdef::text || ' ' || array_to_string(proconfig, ';') FROM pg_proc
    WHERE oid = 'public.current_legal_versions()'::regprocedure),
  'i false search_path=public, pg_temp');
SELECT pg_temp.eq('current_legal_versions: só o dono executa',
  (SELECT count(*)::text FROM pg_proc f, aclexplode(f.proacl) a
    WHERE f.oid = 'public.current_legal_versions()'::regprocedure AND a.grantee <> f.proowner), '0');

-- ---------------------------------------------------------------------------
-- B) Aceite pelo próprio usuário
-- ---------------------------------------------------------------------------
SELECT pg_temp.eq('antes: não aceitou', pg_temp.has('pat', '2026-06-15', '2026-06-15'), 'false');
SELECT pg_temp.eq('aceitar', pg_temp.accept('pat', '2026-06-15', '2026-06-15'), 'ok:1');
SELECT pg_temp.eq('grava 2 linhas first-login', pg_temp.rows_of('pat'),
  'privacy:2026-06-15:first-login,terms:2026-06-15:first-login');
SELECT pg_temp.eq('clínica do perfil e horário do servidor',
  (SELECT bool_and(clinic_id = (SELECT clinic FROM _u WHERE k = 'pat')
                   AND accepted_at = now() AND metadata = '{}'::jsonb)::text
     FROM public.legal_consents WHERE profile_id = pg_temp.uid('pat')), 'true');
SELECT pg_temp.eq('depois: aceitou', pg_temp.has('pat', '2026-06-15', '2026-06-15'), 'true');
SELECT pg_temp.eq('não grava para outra pessoa', pg_temp.rows_of('outro'), 'nenhum');
SELECT pg_temp.eq('aceite de um não vale para outro', pg_temp.has('outro', '2026-06-15', '2026-06-15'), 'false');

-- Idempotência: a segunda chamada não duplica nem muda a data original.
UPDATE public.legal_consents SET accepted_at = '2026-06-20T10:00:00Z'
 WHERE profile_id = pg_temp.uid('pat');
SELECT pg_temp.eq('repetir', pg_temp.accept('pat', '2026-06-15', '2026-06-15'), 'ok:1');
SELECT pg_temp.eq('repetir não duplica nem altera',
  (SELECT count(*)::text || ' ' || bool_and(accepted_at = '2026-06-20T10:00:00Z')::text
     FROM public.legal_consents WHERE profile_id = pg_temp.uid('pat')), '2 true');

-- Versão nova (o servidor passa a outra versão vigente, só nesta transação):
-- precisa aceitar de novo; o aceite antigo fica.
CREATE OR REPLACE FUNCTION public.current_legal_versions(OUT terms text, OUT privacy text)
LANGUAGE sql IMMUTABLE SET search_path = public, pg_temp
AS $$ SELECT '2027-01-01'::text, '2027-01-01'::text; $$;

SELECT pg_temp.eq('versão nova no servidor: a antiga é recusada',
  pg_temp.accept('outro', '2026-06-15', '2026-06-15'), '22023');
SELECT pg_temp.eq('versão nova: ' || label, pg_temp.has('pat', t, p), 'false')
FROM (VALUES ('só termos', '2027-01-01', '2026-06-15'), ('só política', '2026-06-15', '2027-01-01'),
             ('as duas', '2027-01-01', '2027-01-01')) AS v(label, t, p);
SELECT pg_temp.eq('aceitar versão nova', pg_temp.accept('pat', '2027-01-01', '2027-01-01'), 'ok:1');
SELECT pg_temp.eq('mantém as antigas',
  (SELECT count(*)::text FROM public.legal_consents WHERE profile_id = pg_temp.uid('pat')), '4');
SELECT pg_temp.eq('versão nova aceita', pg_temp.has('pat', '2027-01-01', '2027-01-01'), 'true');

CREATE OR REPLACE FUNCTION public.current_legal_versions(OUT terms text, OUT privacy text)
LANGUAGE sql IMMUTABLE SET search_path = public, pg_temp
AS $$ SELECT '2026-06-15'::text, '2026-06-15'::text; $$;

-- Espaços nas pontas não criam versão diferente.
SELECT pg_temp.eq('aceitar com espaços', pg_temp.accept('outro', ' 2026-06-15 ', E'2026-06-15\n'), 'ok:1');
SELECT pg_temp.eq('versão gravada limpa', pg_temp.rows_of('outro'),
  'privacy:2026-06-15:first-login,terms:2026-06-15:first-login');
SELECT pg_temp.eq('consulta com espaços', pg_temp.has('outro', E'\t2026-06-15', '2026-06-15 '), 'true');

-- Todos os papéis.
SELECT pg_temp.eq('aceitar ' || k, pg_temp.accept(k, '2026-06-15', '2026-06-15'), 'ok:1')
FROM unnest(ARRAY['psy', 'plat']) k;
SELECT pg_temp.eq('aceitou ' || k, pg_temp.has(k, '2026-06-15', '2026-06-15'), 'true')
FROM unnest(ARRAY['psy', 'plat']) k;

-- Caminho do convite (service_role) continua e vale como aceite.
SELECT pg_temp.eq('convite grava com service_role', pg_temp.run_as('service_role', NULL, format(
  $s$INSERT INTO public.legal_consents (clinic_id, profile_id, document_type, document_version, source)
     VALUES (%1$L, %2$L, 'terms', '2026-06-15', 'patient-invitation'),
            (%1$L, %2$L, 'privacy', '2026-06-15', 'patient-invitation')$s$,
  (SELECT clinic FROM _u WHERE k = 'convite'), pg_temp.uid('convite'))), 'ok:2');
SELECT pg_temp.eq('vindo do convite já aceitou', pg_temp.has('convite', '2026-06-15', '2026-06-15'), 'true');
SELECT pg_temp.eq('repetir sobre o convite', pg_temp.accept('convite', '2026-06-15', '2026-06-15'), 'ok:1');
SELECT pg_temp.eq('origem do convite preservada', pg_temp.rows_of('convite'),
  'privacy:2026-06-15:patient-invitation,terms:2026-06-15:patient-invitation');

-- Só um dos dois documentos: não conta; aceitar completa o que falta.
INSERT INTO public.legal_consents (clinic_id, profile_id, document_type, document_version, source)
SELECT clinic, id, 'terms', '2026-06-15', 'sql-test' FROM _u WHERE k = 'metade';
SELECT pg_temp.eq('só termos não basta', pg_temp.has('metade', '2026-06-15', '2026-06-15'), 'false');
SELECT pg_temp.eq('completar', pg_temp.accept('metade', '2026-06-15', '2026-06-15'), 'ok:1');
SELECT pg_temp.eq('completou só a política', pg_temp.rows_of('metade'),
  'privacy:2026-06-15:first-login,terms:2026-06-15:sql-test');

-- ---------------------------------------------------------------------------
-- C) Recusas
-- ---------------------------------------------------------------------------
CREATE TEMP TABLE _before AS SELECT count(*) AS n FROM public.legal_consents;

-- Usa quem ainda não tem aceite algum, para qualquer gravação indevida aparecer.
DELETE FROM public.legal_consents WHERE profile_id = pg_temp.uid('psy');
UPDATE _before SET n = (SELECT count(*) FROM public.legal_consents);

SELECT pg_temp.eq('versão vazia: ' || label, pg_temp.accept('psy', t, p), '22023')
FROM (VALUES
  ('termos', '', '2026-06-15'), ('política', '2026-06-15', ''), ('as duas', '', ''),
  ('só espaços', '   ', '2026-06-15'), ('só quebra de linha', '2026-06-15', E'\r\n\t'),
  ('termos nulo', NULL, '2026-06-15'), ('política nula', '2026-06-15', NULL)
) AS v(label, t, p);

SELECT pg_temp.eq('versão não vigente: ' || label, pg_temp.accept('psy', t, p), '22023')
FROM (VALUES
  ('futura nas duas', '2027-01-01', '2027-01-01'),
  ('futura só nos termos', '2027-01-01', '2026-06-15'),
  ('futura só na política', '2026-06-15', '2027-01-01'),
  ('antiga', '2025-01-01', '2025-01-01'),
  ('inventada', 'qualquer-coisa', 'qualquer-coisa'),
  ('vigente com sufixo', '2026-06-15x', '2026-06-15'),
  ('65 caracteres', repeat('9', 65), '2026-06-15'),
  ('vigente seguida de 100 caracteres', '2026-06-15', '2026-06-15' || repeat('a', 100)),
  ('1 MB', repeat('a', 1048576), repeat('a', 1048576))
) AS v(label, t, p);
SELECT pg_temp.eq('consulta com versão vazia ou nula', pg_temp.has('pat', '', NULL), 'false');

SELECT pg_temp.eq('recusa: ' || k, pg_temp.accept(k, '2026-06-15', '2026-06-15'), '42501')
FROM unnest(ARRAY['inativo', 'semperfil']) k;
SELECT pg_temp.eq('recusa: sessão sem usuário', pg_temp.run_as('authenticated', NULL,
  'SELECT public.accept_current_legal_documents(''2026-06-15'', ''2026-06-15'')'), '42501');
SELECT pg_temp.eq('sem usuário: consulta é falsa', pg_temp.has('ninguem', '2026-06-15', '2026-06-15'), 'false');

SELECT pg_temp.eq('recusas não gravam nada',
  (SELECT count(*) FROM public.legal_consents)::text, (SELECT n FROM _before)::text);

-- ---------------------------------------------------------------------------
-- D) Acesso direto à tabela
-- ---------------------------------------------------------------------------
CREATE TEMP TABLE _w (op text, sql text);
INSERT INTO _w
SELECT 'insert próprio', format(
  $s$INSERT INTO public.legal_consents (clinic_id, profile_id, document_type, document_version, accepted_at, source)
     VALUES (%L, %L, 'terms', '2029-01-01', '2000-01-01', 'forjado')$s$,
  clinic, id) FROM _u WHERE k = 'pat'
UNION ALL
SELECT 'insert de outra pessoa', format(
  $s$INSERT INTO public.legal_consents (clinic_id, profile_id, document_type, document_version)
     VALUES (%L, %L, 'terms', '2029-01-01')$s$, clinic, id) FROM _u WHERE k = 'outro'
UNION ALL
SELECT 'upsert', format(
  $s$INSERT INTO public.legal_consents (clinic_id, profile_id, document_type, document_version)
     VALUES (%L, %L, 'terms', '2026-06-15')
     ON CONFLICT (profile_id, document_type, document_version) DO UPDATE SET source = 'forjado'$s$,
  clinic, id) FROM _u WHERE k = 'pat';

SELECT pg_temp.eq(w.op || ' (' || a.who || ')',
  pg_temp.run_as('authenticated', pg_temp.uid(a.who), w.sql), '42501')
FROM _w w CROSS JOIN (VALUES ('pat'), ('psy'), ('plat')) AS a(who);

SELECT pg_temp.eq(w.op || ' (anon)', pg_temp.run_as('anon', NULL, w.sql), '42501') FROM _w w;

-- O aceite gravado não muda nem some pela API: sem privilégio algum de escrita.
CREATE TEMP TABLE _m (op text, sql text);
INSERT INTO _m VALUES
  ('update', 'UPDATE public.legal_consents SET accepted_at = ''2000-01-01'', source = ''forjado'''),
  ('delete', 'DELETE FROM public.legal_consents'),
  ('truncate', 'TRUNCATE public.legal_consents'),
  ('select for update', 'SELECT id FROM public.legal_consents FOR UPDATE');

SELECT pg_temp.eq(m.op || ' (' || a.who || ')',
  pg_temp.run_as('authenticated', pg_temp.uid(a.who), m.sql), '42501')
FROM _m m CROSS JOIN (VALUES ('pat'), ('psy'), ('plat')) AS a(who);

SELECT pg_temp.eq(m.op || ' (anon)', pg_temp.run_as('anon', NULL, m.sql), '42501') FROM _m m;
SELECT pg_temp.eq('select (anon)', pg_temp.run_as('anon', NULL,
  'SELECT id FROM public.legal_consents'), '42501');

-- Leitura continua: cada um vê o seu; platform_admin vê todos.
SELECT pg_temp.eq('select próprio', pg_temp.run_as('authenticated', pg_temp.uid('pat'),
  'SELECT id FROM public.legal_consents'), 'ok:4');
SELECT pg_temp.eq('select de outra pessoa', pg_temp.run_as('authenticated', pg_temp.uid('pat'),
  format('SELECT id FROM public.legal_consents WHERE profile_id = %L', pg_temp.uid('outro'))), 'ok:0');
SELECT pg_temp.eq('select platform_admin', pg_temp.run_as('authenticated', pg_temp.uid('plat'),
  format('SELECT id FROM public.legal_consents WHERE profile_id = %L', pg_temp.uid('pat'))), 'ok:4');

-- Segunda barreira: mesmo se o privilégio voltar por engano, a RLS não deixa.
GRANT INSERT, UPDATE, DELETE ON public.legal_consents TO authenticated;
SELECT pg_temp.eq('sem policy: ' || op, pg_temp.run_as('authenticated', pg_temp.uid('pat'), sql), '42501')
FROM _w WHERE op <> 'upsert';
SELECT pg_temp.eq('sem policy: ' || op, pg_temp.run_as('authenticated', pg_temp.uid('pat'), sql), 'ok:0')
FROM _m WHERE op IN ('update', 'delete');
REVOKE INSERT, UPDATE, DELETE ON public.legal_consents FROM authenticated;

SELECT pg_temp.eq('depois das tentativas: nada forjado',
  (SELECT count(*)::text || ' ' || count(*) FILTER (WHERE source = 'forjado' OR accepted_at < '2026-01-01')::text
     FROM public.legal_consents),
  (SELECT n FROM _before)::text || ' 0');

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
    RAISE EXCEPTION 'aceite dos termos: % de % verificações falharam', v_fail, v_total;
  END IF;
  RAISE NOTICE 'aceite dos termos: % verificações ok', v_total;
END $$;

ROLLBACK;
