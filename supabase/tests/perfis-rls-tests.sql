-- PERFIS_RLS: leitura de public.profiles por papel (migration 20261208120000_perfis_leitura_restrita.sql).
-- Stack LOCAL apenas; uma transação que termina em ROLLBACK; dados fictícios (ids f8…).
-- Cada caso roda numa subtransação revertida; papel testado via SET LOCAL ROLE + claims.
-- Rodar (aplica a migration dentro da mesma transação, sem gravar nada):
--   bash supabase/tests/perfis-rls-roundtrip.sh
-- Direto (com a migration já aplicada no banco local):
--   docker exec -i supabase_db_App_Clinica_Psicologia psql -U postgres -v ON_ERROR_STOP=1 < supabase/tests/perfis-rls-tests.sql
BEGIN;

-- ---------- fixtures (como postgres) ----------
INSERT INTO public.clinics (id, name) VALUES
  ('f8100000-0000-4000-8000-000000000001', 'Clinica Perfis A'),
  ('f8100000-0000-4000-8000-000000000002', 'Clinica Perfis B');

INSERT INTO auth.users (instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
  confirmation_token, recovery_token, email_change_token_new, email_change,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at)
SELECT '00000000-0000-0000-0000-000000000000', ('f8200000-0000-4000-8000-0000000000' || n)::uuid,
  'authenticated', 'authenticated', 'pr-' || n || '@esquemacore.test', crypt('PerfisTest2026!', gen_salt('bf')),
  timezone('utc', now()), '', '', '', '', '{"provider":"email","providers":["email"]}'::jsonb, '{}'::jsonb,
  timezone('utc', now()), timezone('utc', now())
FROM unnest(ARRAY['0a','a1','a2','a3','b1','b2','c1','c2','d1']) AS n;
-- 0a platform_admin · a1 psicóloga responsável (A) · a2 psicóloga que liberou recurso (A)
-- a3 outra psicóloga (A) · b1 paciente 1 (A, de a1) · b2 paciente 2 (A, de a1)
-- c1 psicóloga da clínica B · c2 paciente da clínica B · d1 admin legado (A)

INSERT INTO public.profiles (id, clinic_id, full_name, email, phone, role, is_active, can_receive_patients, patient_assignment_limit) VALUES
  ('f8200000-0000-4000-8000-00000000000a', 'f8100000-0000-4000-8000-000000000002', 'Admin Plataforma', 'pr-0a@esquemacore.test', NULL, 'platform_admin', true, false, NULL),
  ('f8200000-0000-4000-8000-0000000000a1', 'f8100000-0000-4000-8000-000000000001', 'Psi Responsavel', 'pr-a1@esquemacore.test', '11 0000-0001', 'psychologist', true, true, 10),
  ('f8200000-0000-4000-8000-0000000000a2', 'f8100000-0000-4000-8000-000000000001', 'Psi Liberou', 'pr-a2@esquemacore.test', '11 0000-0002', 'psychologist', true, true, 10),
  ('f8200000-0000-4000-8000-0000000000a3', 'f8100000-0000-4000-8000-000000000001', 'Psi Outra', 'pr-a3@esquemacore.test', '11 0000-0003', 'psychologist', true, true, 10),
  ('f8200000-0000-4000-8000-0000000000b1', 'f8100000-0000-4000-8000-000000000001', 'Pac Um', 'pr-b1@esquemacore.test', '11 0000-0004', 'patient', true, false, NULL),
  ('f8200000-0000-4000-8000-0000000000b2', 'f8100000-0000-4000-8000-000000000001', 'Pac Dois', 'pr-b2@esquemacore.test', '11 0000-0005', 'patient', true, false, NULL),
  ('f8200000-0000-4000-8000-0000000000c1', 'f8100000-0000-4000-8000-000000000002', 'Psi Clinica B', 'pr-c1@esquemacore.test', NULL, 'psychologist', true, true, 10),
  ('f8200000-0000-4000-8000-0000000000c2', 'f8100000-0000-4000-8000-000000000002', 'Pac Clinica B', 'pr-c2@esquemacore.test', NULL, 'patient', true, false, NULL),
  ('f8200000-0000-4000-8000-0000000000d1', 'f8100000-0000-4000-8000-000000000001', 'Admin Legado', 'pr-d1@esquemacore.test', NULL, 'admin', true, false, NULL)
ON CONFLICT (id) DO UPDATE SET clinic_id = EXCLUDED.clinic_id, role = EXCLUDED.role, is_active = true,
  full_name = EXCLUDED.full_name, email = EXCLUDED.email, phone = EXCLUDED.phone,
  can_receive_patients = EXCLUDED.can_receive_patients, patient_assignment_limit = EXCLUDED.patient_assignment_limit;

INSERT INTO public.patients (id, clinic_id, profile_id, responsible_psychologist_id, full_name, birth_date) VALUES
  ('f8300000-0000-4000-8000-000000000001', 'f8100000-0000-4000-8000-000000000001', 'f8200000-0000-4000-8000-0000000000b1', 'f8200000-0000-4000-8000-0000000000a1', 'Pac Ficticio Um', '1990-01-01'),
  ('f8300000-0000-4000-8000-000000000002', 'f8100000-0000-4000-8000-000000000001', 'f8200000-0000-4000-8000-0000000000b2', 'f8200000-0000-4000-8000-0000000000a1', 'Pac Ficticio Dois', '1991-01-01'),
  ('f8300000-0000-4000-8000-000000000003', 'f8100000-0000-4000-8000-000000000002', 'f8200000-0000-4000-8000-0000000000c2', 'f8200000-0000-4000-8000-0000000000c1', 'Pac Ficticio B', '1992-01-01');

INSERT INTO public.therapy_resources (id, clinic_id, title) VALUES
  ('f8400000-0000-4000-8000-000000000001', 'f8100000-0000-4000-8000-000000000001', 'Recurso Ficticio'),
  ('f8400000-0000-4000-8000-000000000002', 'f8100000-0000-4000-8000-000000000001', 'Recurso Nao Liberado');
-- recurso liberado à paciente 1 pela psicóloga a2 (não é a responsável)
INSERT INTO public.patient_resource_access (id, patient_id, resource_id, released_by_profile_id) VALUES
  ('f8500000-0000-4000-8000-000000000001', 'f8300000-0000-4000-8000-000000000001', 'f8400000-0000-4000-8000-000000000001', 'f8200000-0000-4000-8000-0000000000a2');

CREATE TEMP TABLE _pr (passed int NOT NULL DEFAULT 0);
INSERT INTO _pr VALUES (0);
CREATE TEMP TABLE _falhas (label text NOT NULL);
GRANT ALL ON _pr, _falhas TO authenticated, anon;
-- -v soft=1: registra as falhas e só aborta no fim, listando todas (usado na contraprova).
\if :{?soft}
SELECT set_config('pr.soft', '1', false);
\else
SELECT set_config('pr.soft', '0', false);
\endif

-- Executa `stmt` como `actor` no papel `db_role` (authenticated ou anon). `setup` (opcional)
-- roda antes como postgres, dentro do mesmo caso. Esperado: 'rows=N' (linhas devolvidas/
-- afetadas) ou 'err=SQLSTATE'. Cada caso é revertido (setup incluso).
CREATE FUNCTION pg_temp.run_as(label text, db_role text, actor text, stmt text, expect text, setup text DEFAULT NULL) RETURNS void
LANGUAGE plpgsql AS $$
DECLARE got text; n bigint;
BEGIN
  BEGIN
    IF setup IS NOT NULL THEN EXECUTE setup; END IF;
    PERFORM set_config('request.jwt.claim.sub', coalesce(actor, ''), true);
    PERFORM set_config('request.jwt.claims',
      CASE WHEN actor IS NULL THEN jsonb_build_object('role', db_role)
           ELSE jsonb_build_object('sub', actor, 'role', db_role) END::text, true);
    EXECUTE format('SET LOCAL ROLE %I', db_role);
    BEGIN
      EXECUTE stmt;
      GET DIAGNOSTICS n = ROW_COUNT;
      got := 'rows=' || n;
    EXCEPTION WHEN OTHERS THEN
      got := 'err=' || SQLSTATE;
    END;
    RESET ROLE;
    RAISE EXCEPTION USING ERRCODE = 'ZB002', MESSAGE = 'case rollback';
  EXCEPTION WHEN SQLSTATE 'ZB002' THEN NULL;
  END;
  IF got IS DISTINCT FROM expect THEN
    IF current_setting('pr.soft') = '1' THEN
      INSERT INTO _falhas VALUES (label || ' (esperado ' || expect || ', obtido ' || got || ')');
      RETURN;
    END IF;
    RAISE EXCEPTION 'FALHA [%]: esperado %, obtido %', label, expect, got;
  END IF;
  UPDATE _pr SET passed = passed + 1;
END $$;

CREATE FUNCTION pg_temp.run_case(label text, actor text, stmt text, expect text, setup text DEFAULT NULL) RETURNS void
LANGUAGE sql AS $$ SELECT pg_temp.run_as(label, 'authenticated', actor, stmt, expect, setup) $$;

-- ===== 0. Catálogo (sem chamar a função como papel sem EXECUTE: derruba o Postgres local) =====
-- -v sem_catalogo=1 pula esta seção (contraprova: rodar sem a migration e ver os casos de leitura falharem)
\if :{?sem_catalogo}
\else
DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname = 'public' AND tablename = 'profiles'
                 AND policyname = 'profiles_select_scoped' AND cmd = 'SELECT' AND roles = '{authenticated}') THEN
    RAISE EXCEPTION 'FALHA [policy profiles_select_scoped ausente ou não restrita a authenticated]';
  END IF;
  IF EXISTS (SELECT 1 FROM pg_policies WHERE schemaname = 'public' AND tablename = 'profiles'
             AND policyname = 'profiles_select_clinic_or_self') THEN
    RAISE EXCEPTION 'FALHA [policy antiga profiles_select_clinic_or_self ainda existe]';
  END IF;
  IF (SELECT count(*) FROM pg_policies WHERE schemaname = 'public' AND tablename = 'profiles' AND cmd IN ('SELECT', 'ALL')) <> 1 THEN
    RAISE EXCEPTION 'FALHA [mais de uma policy de leitura em profiles]';
  END IF;
  IF NOT (SELECT prosecdef AND provolatile = 's' AND proconfig = ARRAY['search_path=""']
          FROM pg_proc WHERE oid = 'public.patient_visible_profile_ids()'::regprocedure) THEN
    RAISE EXCEPTION 'FALHA [patient_visible_profile_ids deve ser SECURITY DEFINER, STABLE, search_path vazio]';
  END IF;
  IF has_function_privilege('anon', 'public.patient_visible_profile_ids()', 'EXECUTE')
     OR NOT has_function_privilege('authenticated', 'public.patient_visible_profile_ids()', 'EXECUTE')
     OR EXISTS (SELECT 1 FROM pg_proc p, aclexplode(p.proacl) a
                WHERE p.oid = 'public.patient_visible_profile_ids()'::regprocedure AND a.grantee = 0) THEN
    RAISE EXCEPTION 'FALHA [EXECUTE de patient_visible_profile_ids: só authenticated, sem PUBLIC/anon]';
  END IF;
  -- a policy não chama função por linha: toda função aparece dentro de (SELECT ...) (InitPlan)
  IF (SELECT qual FROM pg_policies WHERE tablename = 'profiles' AND policyname = 'profiles_select_scoped')
     !~ 'ANY \(\( SELECT patient_visible_profile_ids\(\) AS patient_visible_profile_ids\)::uuid\[\]\)' THEN
    RAISE EXCEPTION 'FALHA [policy deve usar (SELECT patient_visible_profile_ids())]';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgrelid = 'public.patient_resource_access'::regclass
                 AND tgname = 'trg_patient_resource_access_guard_writes' AND tgenabled = 'O')
     OR NOT (SELECT prosecdef AND proconfig = ARRAY['search_path=""']
             FROM pg_proc WHERE oid = 'public.guard_patient_resource_access_writes()'::regprocedure)
     OR has_function_privilege('authenticated', 'public.guard_patient_resource_access_writes()', 'EXECUTE')
     OR has_function_privilege('anon', 'public.guard_patient_resource_access_writes()', 'EXECUTE') THEN
    RAISE EXCEPTION 'FALHA [gatilho guard em patient_resource_access ausente, ou função sem DEFINER/search_path, ou com EXECUTE aberto]';
  END IF;
  IF to_regprocedure('public.can_read_profile(uuid)') IS NOT NULL THEN
    RAISE EXCEPTION 'FALHA [função do ciclo 1 can_read_profile não deveria existir]';
  END IF;
  UPDATE _pr SET passed = passed + 1;
END $$;
\endif

-- ===== 1. Paciente =====
-- lista inteira (sem filtro, inclui dados do seed local): só ela, a responsável e quem liberou recurso
SELECT pg_temp.run_case('paciente 1 lê só 3 perfis no banco todo', 'f8200000-0000-4000-8000-0000000000b1',
  $s$SELECT 1 FROM public.profiles$s$, 'rows=3');
SELECT pg_temp.run_case('paciente 1 lê o próprio perfil (colunas do profile_repository)', 'f8200000-0000-4000-8000-0000000000b1',
  $s$SELECT id, clinic_id, role, full_name, email, phone, is_active, created_at, avatar_type, avatar_path, avatar_url, avatar_config, avatar_updated_at
     FROM public.profiles WHERE id = 'f8200000-0000-4000-8000-0000000000b1'$s$, 'rows=1');
SELECT pg_temp.run_case('paciente 1 lê a psicóloga responsável, com e-mail e telefone (D1)', 'f8200000-0000-4000-8000-0000000000b1',
  $s$SELECT full_name, email, phone FROM public.profiles WHERE id = 'f8200000-0000-4000-8000-0000000000a1'$s$, 'rows=1');
SELECT pg_temp.run_case('paciente 1 lê quem liberou o recurso', 'f8200000-0000-4000-8000-0000000000b1',
  $s$SELECT full_name FROM public.profiles WHERE id = 'f8200000-0000-4000-8000-0000000000a2'$s$, 'rows=1');
SELECT pg_temp.run_case('paciente 1 NÃO lê outra paciente da clínica', 'f8200000-0000-4000-8000-0000000000b1',
  $s$SELECT 1 FROM public.profiles WHERE id = 'f8200000-0000-4000-8000-0000000000b2'$s$, 'rows=0');
SELECT pg_temp.run_case('paciente 1 NÃO lê outra psicóloga da clínica', 'f8200000-0000-4000-8000-0000000000b1',
  $s$SELECT 1 FROM public.profiles WHERE id = 'f8200000-0000-4000-8000-0000000000a3'$s$, 'rows=0');
SELECT pg_temp.run_case('paciente 1 NÃO lê admin legado nem platform_admin', 'f8200000-0000-4000-8000-0000000000b1',
  $s$SELECT 1 FROM public.profiles WHERE id IN ('f8200000-0000-4000-8000-0000000000d1', 'f8200000-0000-4000-8000-00000000000a')$s$, 'rows=0');
SELECT pg_temp.run_case('paciente 1 NÃO lê perfis da clínica B', 'f8200000-0000-4000-8000-0000000000b1',
  $s$SELECT 1 FROM public.profiles WHERE clinic_id = 'f8100000-0000-4000-8000-000000000002'$s$, 'rows=0');
SELECT pg_temp.run_case('paciente 1 NÃO acha outra paciente por e-mail', 'f8200000-0000-4000-8000-0000000000b1',
  $s$SELECT 1 FROM public.profiles WHERE email ILIKE 'pr-b2@esquemacore.test'$s$, 'rows=0');
-- embed do getMyPatient (patients_repository:52-53): responsável + o próprio perfil de acesso
SELECT pg_temp.run_case('paciente 1: embed responsible_psychologist + access_profile', 'f8200000-0000-4000-8000-0000000000b1',
  $s$SELECT r.full_name, ap.avatar_type, ap.is_active FROM public.patients p
     JOIN public.profiles r ON r.id = p.responsible_psychologist_id
     JOIN public.profiles ap ON ap.id = p.profile_id
     WHERE p.profile_id = 'f8200000-0000-4000-8000-0000000000b1'$s$, 'rows=1');
-- embed released_by (therapy_resources_repository:27)
SELECT pg_temp.run_case('paciente 1: embed released_by do recurso', 'f8200000-0000-4000-8000-0000000000b1',
  $s$SELECT rb.full_name FROM public.patient_resource_access a
     JOIN public.profiles rb ON rb.id = a.released_by_profile_id
     WHERE a.patient_id = 'f8300000-0000-4000-8000-000000000001'$s$, 'rows=1');
SELECT pg_temp.run_case('paciente 2 (sem recurso) lê só ela e a responsável', 'f8200000-0000-4000-8000-0000000000b2',
  $s$SELECT 1 FROM public.profiles$s$, 'rows=2');
SELECT pg_temp.run_case('paciente 2 NÃO lê quem liberou recurso a outra paciente', 'f8200000-0000-4000-8000-0000000000b2',
  $s$SELECT 1 FROM public.profiles WHERE id = 'f8200000-0000-4000-8000-0000000000a2'$s$, 'rows=0');
-- própria escrita continua (UPDATE ... RETURNING precisa enxergar a linha)
SELECT pg_temp.run_case('paciente 1 atualiza o próprio nome e lê de volta', 'f8200000-0000-4000-8000-0000000000b1',
  $s$UPDATE public.profiles SET full_name = 'Pac Um Novo' WHERE id = 'f8200000-0000-4000-8000-0000000000b1' RETURNING id$s$, 'rows=1');
SELECT pg_temp.run_case('paciente 1 NÃO muda o próprio papel (trigger)', 'f8200000-0000-4000-8000-0000000000b1',
  $s$UPDATE public.profiles SET role = 'psychologist' WHERE id = 'f8200000-0000-4000-8000-0000000000b1'$s$, 'err=42501');
SELECT pg_temp.run_case('paciente 1 NÃO atualiza a responsável', 'f8200000-0000-4000-8000-0000000000b1',
  $s$UPDATE public.profiles SET full_name = 'X' WHERE id = 'f8200000-0000-4000-8000-0000000000a1'$s$, 'rows=0');
-- O gatilho BEFORE validate_patient_clinic_refs roda ANTES do WITH CHECK de patients_update_staff:
-- se ele não enxergasse o perfil da paciente ou da responsável, o erro seria P0001; com a leitura
-- liberada ele passa e quem barra é o WITH CHECK (42501, igual a antes da migration).
SELECT pg_temp.run_case('trigger de patients como paciente: lê os perfis e depois o WITH CHECK barra', 'f8200000-0000-4000-8000-0000000000b1',
  $s$UPDATE public.patients SET full_name = 'X' WHERE id = 'f8300000-0000-4000-8000-000000000001'$s$, 'err=42501');
SELECT pg_temp.run_case('trigger de patients como paciente: responsável de outra clínica é barrada no gatilho', 'f8200000-0000-4000-8000-0000000000b1',
  $s$UPDATE public.patients SET responsible_psychologist_id = 'f8200000-0000-4000-8000-0000000000c1' WHERE id = 'f8300000-0000-4000-8000-000000000001'$s$, 'err=P0001');

-- ===== 2. Psicóloga (como hoje: clínica inteira) =====
SELECT pg_temp.run_case('psicóloga a1 lê todos os perfis da clínica A', 'f8200000-0000-4000-8000-0000000000a1',
  $s$SELECT 1 FROM public.profiles WHERE id::text LIKE 'f82%' AND clinic_id = 'f8100000-0000-4000-8000-000000000001'$s$, 'rows=6');
SELECT pg_temp.run_case('psicóloga a1 NÃO lê a clínica B', 'f8200000-0000-4000-8000-0000000000a1',
  $s$SELECT 1 FROM public.profiles WHERE clinic_id = 'f8100000-0000-4000-8000-000000000002'$s$, 'rows=0');
-- Edge: create-patient-invitation assertProfileInClinic (_shared/auth.ts:62)
SELECT pg_temp.run_case('edge assertProfileInClinic: lê outra psicóloga da clínica', 'f8200000-0000-4000-8000-0000000000a1',
  $s$SELECT id, role, clinic_id FROM public.profiles WHERE id = 'f8200000-0000-4000-8000-0000000000a3'$s$, 'rows=1');
-- Edge: assertPsychologistCanReceivePatient (_shared/auth.ts:73)
SELECT pg_temp.run_case('edge assertPsychologistCanReceivePatient: lê cotas da psicóloga', 'f8200000-0000-4000-8000-0000000000a1',
  $s$SELECT id, role, clinic_id, is_active, can_receive_patients, patient_assignment_limit FROM public.profiles WHERE id = 'f8200000-0000-4000-8000-0000000000a3'$s$, 'rows=1');
-- Edge: assertEmailAvailableInClinic (_shared/auth.ts:118): e-mail de paciente da clínica precisa aparecer
SELECT pg_temp.run_case('edge assertEmailAvailableInClinic: acha e-mail já usado na clínica', 'f8200000-0000-4000-8000-0000000000a1',
  $s$SELECT id FROM public.profiles WHERE clinic_id = 'f8100000-0000-4000-8000-000000000001' AND email ILIKE 'pr-b2@esquemacore.test' LIMIT 1$s$, 'rows=1');
SELECT pg_temp.run_case('psicóloga a3 (sem pacientes) também lê a clínica', 'f8200000-0000-4000-8000-0000000000a3',
  $s$SELECT 1 FROM public.profiles WHERE id::text LIKE 'f82%' AND clinic_id = 'f8100000-0000-4000-8000-000000000001'$s$, 'rows=6');
-- trigger validate_patient_clinic_refs (SECURITY INVOKER: lê profile_id e responsável com o papel de quem escreve)
SELECT pg_temp.run_case('trigger de patients: psicóloga atualiza paciente (lê perfil da paciente e o próprio)', 'f8200000-0000-4000-8000-0000000000a1',
  $s$UPDATE public.patients SET full_name = 'Pac Ficticio Um Editado' WHERE id = 'f8300000-0000-4000-8000-000000000001'$s$, 'rows=1');
SELECT pg_temp.run_case('trigger de patients: psicóloga cadastra paciente com perfil de acesso', 'f8200000-0000-4000-8000-0000000000a1',
  $s$INSERT INTO public.patients (id, clinic_id, profile_id, responsible_psychologist_id, full_name, birth_date)
     VALUES ('f8300000-0000-4000-8000-000000000009', 'f8100000-0000-4000-8000-000000000001',
       'f8200000-0000-4000-8000-0000000000d1', 'f8200000-0000-4000-8000-0000000000a1', 'Pac Novo', '1993-01-01')$s$, 'rows=1');
SELECT pg_temp.run_case('trigger de patients: responsável de outra clínica continua barrada', 'f8200000-0000-4000-8000-0000000000a1',
  $s$INSERT INTO public.patients (id, clinic_id, responsible_psychologist_id, full_name, birth_date)
     VALUES ('f8300000-0000-4000-8000-00000000000a', 'f8100000-0000-4000-8000-000000000001',
       'f8200000-0000-4000-8000-0000000000c1', 'Pac Errado', '1993-01-01')$s$, 'err=P0001');

-- ===== 3. platform_admin (como hoje: tudo) =====
-- Edge: delete-staff-user:55 e update-psychologist-access:59/79 leem a equipe com o JWT de quem chama
SELECT pg_temp.run_case('platform_admin lê todos os perfis das duas clínicas', 'f8200000-0000-4000-8000-00000000000a',
  $s$SELECT 1 FROM public.profiles WHERE id::text LIKE 'f82%'$s$, 'rows=9');
SELECT pg_temp.run_case('edge delete-staff-user/update-psychologist-access: admin lê psicóloga de outra clínica', 'f8200000-0000-4000-8000-00000000000a',
  $s$SELECT id, role, clinic_id, can_receive_patients, patient_assignment_limit FROM public.profiles WHERE id = 'f8200000-0000-4000-8000-0000000000a1'$s$, 'rows=1');

-- ===== 4. Outros papéis =====
SELECT pg_temp.run_case('admin legado lê só o próprio perfil', 'f8200000-0000-4000-8000-0000000000d1',
  $s$SELECT 1 FROM public.profiles$s$, 'rows=1');
SELECT pg_temp.run_case('usuário autenticado sem perfil não lê nada', 'f8200000-0000-4000-8000-0000000000ff',
  $s$SELECT 1 FROM public.profiles$s$, 'rows=0');
-- anon: a policy é só TO authenticated, então a função nem é chamada (sem risco de segfault)
SELECT pg_temp.run_as('anon não lê nenhum perfil', 'anon', NULL,
  $s$SELECT 1 FROM public.profiles$s$, 'rows=0');

-- ===== 5. Ataque: released_by_profile_id (ALTA do ciclo 1) =====
-- 5a. a paciente tenta apontar o recurso para outro perfil (PATCH via API): barrado no gatilho
SELECT pg_temp.run_case('ATAQUE paciente PATCH released_by para outra paciente', 'f8200000-0000-4000-8000-0000000000b1',
  $s$UPDATE public.patient_resource_access SET released_by_profile_id = 'f8200000-0000-4000-8000-0000000000b2' WHERE id = 'f8500000-0000-4000-8000-000000000001'$s$, 'err=42501');
SELECT pg_temp.run_case('ATAQUE paciente PATCH released_by para psicóloga da clínica', 'f8200000-0000-4000-8000-0000000000b1',
  $s$UPDATE public.patient_resource_access SET released_by_profile_id = 'f8200000-0000-4000-8000-0000000000a3' WHERE id = 'f8500000-0000-4000-8000-000000000001'$s$, 'err=42501');
SELECT pg_temp.run_case('ATAQUE paciente troca resource_id (recurso não liberado)', 'f8200000-0000-4000-8000-0000000000b1',
  $s$UPDATE public.patient_resource_access SET resource_id = 'f8400000-0000-4000-8000-000000000002' WHERE id = 'f8500000-0000-4000-8000-000000000001'$s$, 'err=42501');
SELECT pg_temp.run_case('ATAQUE paciente muda patient_id', 'f8200000-0000-4000-8000-0000000000b1',
  $s$UPDATE public.patient_resource_access SET patient_id = 'f8300000-0000-4000-8000-000000000002' WHERE id = 'f8500000-0000-4000-8000-000000000001'$s$, 'err=42501');
SELECT pg_temp.run_case('ATAQUE paciente muda released_at', 'f8200000-0000-4000-8000-0000000000b1',
  $s$UPDATE public.patient_resource_access SET released_at = now() - interval '1 year' WHERE id = 'f8500000-0000-4000-8000-000000000001'$s$, 'err=42501');
SELECT pg_temp.run_case('ATAQUE paciente reativa/desativa (is_active)', 'f8200000-0000-4000-8000-0000000000b1',
  $s$UPDATE public.patient_resource_access SET is_active = false WHERE id = 'f8500000-0000-4000-8000-000000000001'$s$, 'err=42501');
SELECT pg_temp.run_case('ATAQUE paciente insere liberação para si', 'f8200000-0000-4000-8000-0000000000b1',
  $s$INSERT INTO public.patient_resource_access (patient_id, resource_id, released_by_profile_id)
     VALUES ('f8300000-0000-4000-8000-000000000001', 'f8400000-0000-4000-8000-000000000002', 'f8200000-0000-4000-8000-0000000000b1')$s$, 'err=42501');
-- 5b. mesmo que released_by aponte para um perfil que não é equipe da clínica (dado legado ou
--     gravado por fora), a paciente não passa a ler esse perfil: 0 perfis novos
SELECT pg_temp.run_case('ATAQUE released_by = outra paciente: nenhum perfil novo (só ela e a responsável)', 'f8200000-0000-4000-8000-0000000000b1',
  $s$SELECT 1 FROM public.profiles$s$, 'rows=2',
  $u$UPDATE public.patient_resource_access SET released_by_profile_id = 'f8200000-0000-4000-8000-0000000000b2' WHERE id = 'f8500000-0000-4000-8000-000000000001'$u$);
SELECT pg_temp.run_case('ATAQUE released_by = outra paciente: não lê essa paciente', 'f8200000-0000-4000-8000-0000000000b1',
  $s$SELECT 1 FROM public.profiles WHERE id = 'f8200000-0000-4000-8000-0000000000b2'$s$, 'rows=0',
  $u$UPDATE public.patient_resource_access SET released_by_profile_id = 'f8200000-0000-4000-8000-0000000000b2' WHERE id = 'f8500000-0000-4000-8000-000000000001'$u$);
SELECT pg_temp.run_case('ATAQUE released_by = psicóloga de outra clínica: não lê', 'f8200000-0000-4000-8000-0000000000b1',
  $s$SELECT 1 FROM public.profiles WHERE id = 'f8200000-0000-4000-8000-0000000000c1'$s$, 'rows=0',
  $u$UPDATE public.patient_resource_access SET released_by_profile_id = 'f8200000-0000-4000-8000-0000000000c1' WHERE id = 'f8500000-0000-4000-8000-000000000001'$u$);
SELECT pg_temp.run_case('ATAQUE released_by = admin legado da clínica: não lê', 'f8200000-0000-4000-8000-0000000000b1',
  $s$SELECT 1 FROM public.profiles WHERE id = 'f8200000-0000-4000-8000-0000000000d1'$s$, 'rows=0',
  $u$UPDATE public.patient_resource_access SET released_by_profile_id = 'f8200000-0000-4000-8000-0000000000d1' WHERE id = 'f8500000-0000-4000-8000-000000000001'$u$);
SELECT pg_temp.run_case('released_by = platform_admin da clínica da paciente: lê', 'f8200000-0000-4000-8000-0000000000b1',
  $s$SELECT 1 FROM public.profiles WHERE id = 'f8200000-0000-4000-8000-00000000000a'$s$, 'rows=1',
  $u$UPDATE public.profiles SET clinic_id = 'f8100000-0000-4000-8000-000000000001' WHERE id = 'f8200000-0000-4000-8000-00000000000a';
     UPDATE public.patient_resource_access SET released_by_profile_id = 'f8200000-0000-4000-8000-00000000000a' WHERE id = 'f8500000-0000-4000-8000-000000000001'$u$);
-- RPC direta: a função só devolve ids que a própria paciente já pode ler
SELECT pg_temp.run_case('RPC patient_visible_profile_ids da paciente 1 = responsável + quem liberou', 'f8200000-0000-4000-8000-0000000000b1',
  $s$SELECT 1 FROM unnest(public.patient_visible_profile_ids()) AS v(id)
     WHERE v.id IN ('f8200000-0000-4000-8000-0000000000a1', 'f8200000-0000-4000-8000-0000000000a2')
     HAVING count(*) = 2 AND count(*) = cardinality(public.patient_visible_profile_ids())$s$, 'rows=1');
SELECT pg_temp.run_case('RPC patient_visible_profile_ids para psicóloga = vazio', 'f8200000-0000-4000-8000-0000000000a1',
  $s$SELECT 1 WHERE cardinality(public.patient_visible_profile_ids()) = 0$s$, 'rows=1');

-- ===== 6. Escrita legítima em patient_resource_access (app de hoje) =====
SELECT pg_temp.run_case('paciente marca como visto (markViewed)', 'f8200000-0000-4000-8000-0000000000b1',
  $s$UPDATE public.patient_resource_access SET viewed_at = now() WHERE id = 'f8500000-0000-4000-8000-000000000001'$s$, 'rows=1');
SELECT pg_temp.run_case('paciente marca como concluído (markCompleted)', 'f8200000-0000-4000-8000-0000000000b1',
  $s$UPDATE public.patient_resource_access SET viewed_at = now(), completed_at = now() WHERE id = 'f8500000-0000-4000-8000-000000000001'$s$, 'rows=1');
SELECT pg_temp.run_case('paciente 2 não marca recurso de outra paciente', 'f8200000-0000-4000-8000-0000000000b2',
  $s$UPDATE public.patient_resource_access SET viewed_at = now() WHERE id = 'f8500000-0000-4000-8000-000000000001'$s$, 'rows=0');
SELECT pg_temp.run_case('psicóloga libera recurso novo (assignResource, released_by = ela)', 'f8200000-0000-4000-8000-0000000000a1',
  $s$INSERT INTO public.patient_resource_access (patient_id, resource_id, released_by_profile_id, is_active, released_at)
     VALUES ('f8300000-0000-4000-8000-000000000001', 'f8400000-0000-4000-8000-000000000002', 'f8200000-0000-4000-8000-0000000000a1', true, now())$s$, 'rows=1');
SELECT pg_temp.run_case('psicóloga reativa (upsert do app) e vira quem liberou', 'f8200000-0000-4000-8000-0000000000a1',
  $s$INSERT INTO public.patient_resource_access (patient_id, resource_id, released_by_profile_id, is_active, released_at)
     VALUES ('f8300000-0000-4000-8000-000000000001', 'f8400000-0000-4000-8000-000000000001', 'f8200000-0000-4000-8000-0000000000a1', true, now())
     ON CONFLICT (patient_id, resource_id) DO UPDATE SET released_by_profile_id = EXCLUDED.released_by_profile_id,
       is_active = EXCLUDED.is_active, released_at = EXCLUDED.released_at$s$, 'rows=1');
SELECT pg_temp.run_case('psicóloga revoga recurso liberado por outra (revokeAccess)', 'f8200000-0000-4000-8000-0000000000a1',
  $s$UPDATE public.patient_resource_access SET is_active = false WHERE id = 'f8500000-0000-4000-8000-000000000001'$s$, 'rows=1');
SELECT pg_temp.run_case('ATAQUE psicóloga grava released_by de outra pessoa', 'f8200000-0000-4000-8000-0000000000a1',
  $s$UPDATE public.patient_resource_access SET released_by_profile_id = 'f8200000-0000-4000-8000-0000000000b2' WHERE id = 'f8500000-0000-4000-8000-000000000001'$s$, 'err=42501');
SELECT pg_temp.run_case('ATAQUE psicóloga insere liberação em nome de outra', 'f8200000-0000-4000-8000-0000000000a1',
  $s$INSERT INTO public.patient_resource_access (patient_id, resource_id, released_by_profile_id)
     VALUES ('f8300000-0000-4000-8000-000000000001', 'f8400000-0000-4000-8000-000000000002', 'f8200000-0000-4000-8000-0000000000a3')$s$, 'err=42501');

DO $$
DECLARE lista text;
BEGIN
  SELECT string_agg(label, E'\n  - ') INTO lista FROM _falhas;
  IF lista IS NOT NULL THEN
    RAISE EXCEPTION E'FALHAS (%):\n  - %', (SELECT count(*) FROM _falhas), lista;
  END IF;
END $$;
SELECT 'perfis-rls: ' || passed || ' casos OK' AS resultado FROM _pr;
ROLLBACK;
