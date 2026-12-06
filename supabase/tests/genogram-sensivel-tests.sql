-- Genograma: "sensível" só da equipe (migration 20261206120000_genogram_sensivel_so_equipe.sql).
-- Stack LOCAL apenas; tudo em uma transação que termina em ROLLBACK; dados fictícios.
-- Cada caso roda numa subtransação revertida; papel testado via SET LOCAL ROLE + claims.
-- Rodar: docker exec -i supabase_db_App_Clinica_Psicologia psql -U postgres -v ON_ERROR_STOP=1 [-v m2=0] < supabase/tests/genogram-sensivel-tests.sql
-- (m2=0 = só a M1; padrão m2=1 = M1+M2. Roundtrip: supabase/tests/genogram-sensivel-roundtrip.sh)
\if :{?m2}
\else
  \set m2 1
\endif
SELECT set_config('gs.m2', :'m2', false);
-- m2=1 (padrão): M1+M2 aplicadas; m2=0: só a M1 (app antigo ainda funciona: select('*') e notes diretos).
BEGIN;

-- ---------- fixtures (como postgres) ----------
INSERT INTO public.clinics (id, name) VALUES
  ('f1000000-0000-4000-8000-000000000001', 'Clinica Genograma A'),
  ('f1000000-0000-4000-8000-000000000002', 'Clinica Genograma B');

INSERT INTO auth.users (instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
  confirmation_token, recovery_token, email_change_token_new, email_change,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at)
SELECT '00000000-0000-0000-0000-000000000000', ('f2000000-0000-4000-8000-0000000000' || n)::uuid,
  'authenticated', 'authenticated', 'gs-' || n || '@esquemacore.test', crypt('GenoTest2026!', gen_salt('bf')),
  timezone('utc', now()), '', '', '', '', '{"provider":"email","providers":["email"]}'::jsonb, '{}'::jsonb,
  timezone('utc', now()), timezone('utc', now())
FROM unnest(ARRAY['a1','a2','b1','b2','b3']) AS n;
-- a1 psicóloga A (clínica A) · a2 psicóloga B (clínica B)
-- b1 paciente 1 (A) · b2 paciente 2 (A, outro paciente) · b3 paciente da clínica B

INSERT INTO public.profiles (id, clinic_id, full_name, email, role, is_active) VALUES
  ('f2000000-0000-4000-8000-0000000000a1', 'f1000000-0000-4000-8000-000000000001', 'Psi A', 'gs-a1@esquemacore.test', 'psychologist', true),
  ('f2000000-0000-4000-8000-0000000000a2', 'f1000000-0000-4000-8000-000000000002', 'Psi B', 'gs-a2@esquemacore.test', 'psychologist', true),
  ('f2000000-0000-4000-8000-0000000000b1', 'f1000000-0000-4000-8000-000000000001', 'Pac 1', 'gs-b1@esquemacore.test', 'patient', true),
  ('f2000000-0000-4000-8000-0000000000b2', 'f1000000-0000-4000-8000-000000000001', 'Pac 2', 'gs-b2@esquemacore.test', 'patient', true),
  ('f2000000-0000-4000-8000-0000000000b3', 'f1000000-0000-4000-8000-000000000002', 'Pac B', 'gs-b3@esquemacore.test', 'patient', true)
ON CONFLICT (id) DO UPDATE SET clinic_id = EXCLUDED.clinic_id, role = EXCLUDED.role, is_active = true;

INSERT INTO public.patients (id, clinic_id, profile_id, responsible_psychologist_id, full_name, birth_date) VALUES
  ('f3000000-0000-4000-8000-000000000001', 'f1000000-0000-4000-8000-000000000001', 'f2000000-0000-4000-8000-0000000000b1', 'f2000000-0000-4000-8000-0000000000a1', 'Pac Ficticio 1', '1990-01-01'),
  ('f3000000-0000-4000-8000-000000000002', 'f1000000-0000-4000-8000-000000000001', 'f2000000-0000-4000-8000-0000000000b2', 'f2000000-0000-4000-8000-0000000000a1', 'Pac Ficticio 2', '1991-01-01'),
  ('f3000000-0000-4000-8000-000000000003', 'f1000000-0000-4000-8000-000000000002', 'f2000000-0000-4000-8000-0000000000b3', 'f2000000-0000-4000-8000-0000000000a2', 'Pac Ficticio B', '1992-01-01');

-- Pessoas do paciente 1: self (da paciente), mae (equipe), tio (equipe, sensível),
-- irma (paciente), prima (paciente, depois marcada sensível pela equipe); pessoa do paciente 2.
INSERT INTO public.genogram_people (id, clinic_id, patient_id, created_by, full_name, relationship_to_patient, is_sensitive) VALUES
  ('f4000000-0000-4000-8000-000000000001', 'f1000000-0000-4000-8000-000000000001', 'f3000000-0000-4000-8000-000000000001', 'f2000000-0000-4000-8000-0000000000b1', 'Self Ficticio', 'self', false),
  ('f4000000-0000-4000-8000-000000000002', 'f1000000-0000-4000-8000-000000000001', 'f3000000-0000-4000-8000-000000000001', 'f2000000-0000-4000-8000-0000000000a1', 'Mae Equipe', 'mother', false),
  ('f4000000-0000-4000-8000-000000000003', 'f1000000-0000-4000-8000-000000000001', 'f3000000-0000-4000-8000-000000000001', 'f2000000-0000-4000-8000-0000000000a1', 'Tio Sensivel', 'uncle', true),
  ('f4000000-0000-4000-8000-000000000004', 'f1000000-0000-4000-8000-000000000001', 'f3000000-0000-4000-8000-000000000001', 'f2000000-0000-4000-8000-0000000000b1', 'Irma Paciente', 'sister', false),
  ('f4000000-0000-4000-8000-000000000005', 'f1000000-0000-4000-8000-000000000001', 'f3000000-0000-4000-8000-000000000001', 'f2000000-0000-4000-8000-0000000000b1', 'Prima Marcada', 'cousin', true),
  ('f4000000-0000-4000-8000-000000000006', 'f1000000-0000-4000-8000-000000000001', 'f3000000-0000-4000-8000-000000000002', 'f2000000-0000-4000-8000-0000000000b2', 'Pessoa Outro Paciente', 'mother', false),
  ('f4000000-0000-4000-8000-000000000007', 'f1000000-0000-4000-8000-000000000002', 'f3000000-0000-4000-8000-000000000003', 'f2000000-0000-4000-8000-0000000000a2', 'Pessoa Clinica B', 'mother', false);

-- Relações: r1 self-mae (equipe); r2 self-tio (pessoa sensível); r3 self-irma (paciente);
-- r4 mae-irma marcada sensível (equipe); r5 irma-prima (pessoa sensível, paciente).
INSERT INTO public.genogram_relationships (id, clinic_id, patient_id, created_by, person_a_id, person_b_id, relationship_type, is_sensitive) VALUES
  ('f5000000-0000-4000-8000-000000000001', 'f1000000-0000-4000-8000-000000000001', 'f3000000-0000-4000-8000-000000000001', 'f2000000-0000-4000-8000-0000000000a1', 'f4000000-0000-4000-8000-000000000001', 'f4000000-0000-4000-8000-000000000002', 'close', false),
  ('f5000000-0000-4000-8000-000000000002', 'f1000000-0000-4000-8000-000000000001', 'f3000000-0000-4000-8000-000000000001', 'f2000000-0000-4000-8000-0000000000a1', 'f4000000-0000-4000-8000-000000000001', 'f4000000-0000-4000-8000-000000000003', 'conflict', false),
  ('f5000000-0000-4000-8000-000000000003', 'f1000000-0000-4000-8000-000000000001', 'f3000000-0000-4000-8000-000000000001', 'f2000000-0000-4000-8000-0000000000b1', 'f4000000-0000-4000-8000-000000000001', 'f4000000-0000-4000-8000-000000000004', 'sibling', false),
  ('f5000000-0000-4000-8000-000000000004', 'f1000000-0000-4000-8000-000000000001', 'f3000000-0000-4000-8000-000000000001', 'f2000000-0000-4000-8000-0000000000a1', 'f4000000-0000-4000-8000-000000000002', 'f4000000-0000-4000-8000-000000000004', 'distant', true),
  ('f5000000-0000-4000-8000-000000000005', 'f1000000-0000-4000-8000-000000000001', 'f3000000-0000-4000-8000-000000000001', 'f2000000-0000-4000-8000-0000000000b1', 'f4000000-0000-4000-8000-000000000004', 'f4000000-0000-4000-8000-000000000005', 'close', false);

INSERT INTO public.patient_timeline_events (id, clinic_id, patient_id, created_by, title) VALUES
  ('f6000000-0000-4000-8000-000000000001', 'f1000000-0000-4000-8000-000000000001', 'f3000000-0000-4000-8000-000000000001', 'f2000000-0000-4000-8000-0000000000b1', 'Evento fictício');
-- ligações: l1 com mae (visível), l2 com tio sensível (some), l3 com irma (da paciente)
INSERT INTO public.timeline_event_people (id, clinic_id, patient_id, event_id, person_id, created_by) VALUES
  ('f7000000-0000-4000-8000-000000000001', 'f1000000-0000-4000-8000-000000000001', 'f3000000-0000-4000-8000-000000000001', 'f6000000-0000-4000-8000-000000000001', 'f4000000-0000-4000-8000-000000000002', 'f2000000-0000-4000-8000-0000000000a1'),
  ('f7000000-0000-4000-8000-000000000002', 'f1000000-0000-4000-8000-000000000001', 'f3000000-0000-4000-8000-000000000001', 'f6000000-0000-4000-8000-000000000001', 'f4000000-0000-4000-8000-000000000003', 'f2000000-0000-4000-8000-0000000000a1'),
  ('f7000000-0000-4000-8000-000000000003', 'f1000000-0000-4000-8000-000000000001', 'f3000000-0000-4000-8000-000000000001', 'f6000000-0000-4000-8000-000000000001', 'f4000000-0000-4000-8000-000000000004', 'f2000000-0000-4000-8000-0000000000b1');

-- self do paciente 2 SEM autoria (legado) e observações (notes) para os testes de leitura
INSERT INTO public.genogram_people (id, clinic_id, patient_id, created_by, full_name, relationship_to_patient, is_sensitive) VALUES
  ('f4000000-0000-4000-8000-000000000008', 'f1000000-0000-4000-8000-000000000001', 'f3000000-0000-4000-8000-000000000002', NULL, 'Self Legado', 'self', false);
INSERT INTO public.genogram_people (id, clinic_id, patient_id, created_by, full_name, relationship_to_patient, is_sensitive) VALUES
  ('f4000000-0000-4000-8000-000000000009', 'f1000000-0000-4000-8000-000000000001', 'f3000000-0000-4000-8000-000000000002', NULL, 'Paciente Legado', 'Paciente', false);
INSERT INTO public.genogram_people (id, clinic_id, patient_id, created_by, full_name, relationship_to_patient, is_sensitive) VALUES
  ('f4000000-0000-4000-8000-00000000000a', 'f1000000-0000-4000-8000-000000000001', 'f3000000-0000-4000-8000-000000000001', 'f2000000-0000-4000-8000-0000000000b1', 'Nova Da Paciente', 'friend', false);
UPDATE public.genogram_people SET notes = 'N-equipe-em-linha-paciente', notes_written_by = 'f2000000-0000-4000-8000-0000000000a1' WHERE id = 'f4000000-0000-4000-8000-00000000000a';
UPDATE public.genogram_people SET notes = 'N-self-equipe', notes_written_by = 'f2000000-0000-4000-8000-0000000000a1' WHERE id = 'f4000000-0000-4000-8000-000000000008';
UPDATE public.genogram_people SET notes = 'N-paciente-propria', notes_written_by = 'f2000000-0000-4000-8000-0000000000b2' WHERE id = 'f4000000-0000-4000-8000-000000000009';
UPDATE public.genogram_people SET notes = 'N-mae-equipe' WHERE id = 'f4000000-0000-4000-8000-000000000002';
UPDATE public.genogram_people SET notes = 'N-tio-sensivel' WHERE id = 'f4000000-0000-4000-8000-000000000003';
UPDATE public.genogram_people SET notes = 'N-irma-paciente' WHERE id = 'f4000000-0000-4000-8000-000000000004';
UPDATE public.genogram_people SET notes = 'N-prima-sensivel' WHERE id = 'f4000000-0000-4000-8000-000000000005';
UPDATE public.genogram_relationships SET notes = 'R1-equipe' WHERE id = 'f5000000-0000-4000-8000-000000000001';
UPDATE public.genogram_relationships SET notes = 'R3-paciente' WHERE id = 'f5000000-0000-4000-8000-000000000003';
-- autoria registrada da paciente nas notas dela; e uma nota HISTÓRICA (autoria NULL) em linha da paciente
UPDATE public.genogram_people SET notes_written_by = 'f2000000-0000-4000-8000-0000000000b1' WHERE id = 'f4000000-0000-4000-8000-000000000004';
UPDATE public.genogram_relationships SET notes_written_by = 'f2000000-0000-4000-8000-0000000000b1' WHERE id = 'f5000000-0000-4000-8000-000000000003';
INSERT INTO public.genogram_people (id, clinic_id, patient_id, created_by, full_name, relationship_to_patient, is_sensitive, notes) VALUES
  ('f4000000-0000-4000-8000-00000000000b', 'f1000000-0000-4000-8000-000000000001', 'f3000000-0000-4000-8000-000000000001', 'f2000000-0000-4000-8000-0000000000b1', 'Legado Na Linha Dela', 'friend', false, 'N-legado-autor-desconhecido');
UPDATE public.genogram_relationships SET notes = 'R4-sensivel' WHERE id = 'f5000000-0000-4000-8000-000000000004';
UPDATE public.genogram_relationships SET notes = 'R5-pessoa-sensivel' WHERE id = 'f5000000-0000-4000-8000-000000000005';

CREATE TEMP TABLE _gs (passed int NOT NULL DEFAULT 0);
INSERT INTO _gs VALUES (0);

-- Executa `stmt` como `actor` (papel authenticated). Esperado:
--   'rows=N' (linhas devolvidas/afetadas) ou 'err=SQLSTATE'. Cada caso é revertido.
CREATE FUNCTION pg_temp.run_case(label text, actor text, stmt text, expect text) RETURNS void
LANGUAGE plpgsql AS $$
DECLARE got text; n bigint;
BEGIN
  BEGIN
    PERFORM set_config('request.jwt.claim.sub', actor, true);
    PERFORM set_config('request.jwt.claims', jsonb_build_object('sub', actor, 'role', 'authenticated')::text, true);
    SET LOCAL ROLE authenticated;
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
    RAISE EXCEPTION 'FALHA [%]: esperado %, obtido %', label, expect, got;
  END IF;
  UPDATE _gs SET passed = passed + 1;
END $$;

-- ===== 1. Leitura: paciente =====
-- pessoas visíveis ao paciente 1: self, mae, irma (tio e prima sensíveis somem; outras pessoas nunca)
SELECT pg_temp.run_case('paciente lê só pessoas não sensíveis', 'f2000000-0000-4000-8000-0000000000b1',
  $s$SELECT 1 FROM public.genogram_people$s$, 'rows=5');
SELECT pg_temp.run_case('paciente não lê pessoa sensível da equipe', 'f2000000-0000-4000-8000-0000000000b1',
  $s$SELECT 1 FROM public.genogram_people WHERE id = 'f4000000-0000-4000-8000-000000000003'$s$, 'rows=0');
SELECT pg_temp.run_case('paciente não lê nem a própria pessoa depois de marcada sensível', 'f2000000-0000-4000-8000-0000000000b1',
  $s$SELECT 1 FROM public.genogram_people WHERE id = 'f4000000-0000-4000-8000-000000000005'$s$, 'rows=0');
-- relações visíveis: r1 (self-mae) e r3 (self-irma); r2 (tio), r4 (marcada), r5 (prima) somem
SELECT pg_temp.run_case('paciente lê relações não sensíveis entre pessoas não sensíveis', 'f2000000-0000-4000-8000-0000000000b1',
  $s$SELECT 1 FROM public.genogram_relationships$s$, 'rows=2');
SELECT pg_temp.run_case('relação some se uma pessoa é sensível', 'f2000000-0000-4000-8000-0000000000b1',
  $s$SELECT 1 FROM public.genogram_relationships WHERE id IN ('f5000000-0000-4000-8000-000000000002','f5000000-0000-4000-8000-000000000005')$s$, 'rows=0');
SELECT pg_temp.run_case('relação marcada sensível some', 'f2000000-0000-4000-8000-0000000000b1',
  $s$SELECT 1 FROM public.genogram_relationships WHERE id = 'f5000000-0000-4000-8000-000000000004'$s$, 'rows=0');
-- ligações: l1 (mae) e l3 (irma); l2 (tio sensível) some
SELECT pg_temp.run_case('ligação evento-pessoa some com pessoa sensível', 'f2000000-0000-4000-8000-0000000000b1',
  $s$SELECT 1 FROM public.timeline_event_people$s$, 'rows=2');
SELECT pg_temp.run_case('ligação com pessoa sensível específica não aparece', 'f2000000-0000-4000-8000-0000000000b1',
  $s$SELECT 1 FROM public.timeline_event_people WHERE person_id = 'f4000000-0000-4000-8000-000000000003'$s$, 'rows=0');
SELECT pg_temp.run_case('paciente 2 não vê nada do paciente 1', 'f2000000-0000-4000-8000-0000000000b2',
  $s$SELECT 1 FROM public.genogram_people WHERE patient_id = 'f3000000-0000-4000-8000-000000000001'$s$, 'rows=0');

-- ===== 2. Leitura: equipe e outra clínica =====
SELECT pg_temp.run_case('psicóloga lê todas as pessoas do paciente 1 (inclusive sensíveis)', 'f2000000-0000-4000-8000-0000000000a1',
  $s$SELECT 1 FROM public.genogram_people WHERE patient_id = 'f3000000-0000-4000-8000-000000000001'$s$, 'rows=7');
SELECT pg_temp.run_case('psicóloga lê todas as relações', 'f2000000-0000-4000-8000-0000000000a1',
  $s$SELECT 1 FROM public.genogram_relationships WHERE patient_id = 'f3000000-0000-4000-8000-000000000001'$s$, 'rows=5');
SELECT pg_temp.run_case('psicóloga lê todas as ligações', 'f2000000-0000-4000-8000-0000000000a1',
  $s$SELECT 1 FROM public.timeline_event_people$s$, 'rows=3');
SELECT pg_temp.run_case('outra clínica não vê pessoas', 'f2000000-0000-4000-8000-0000000000a2',
  $s$SELECT 1 FROM public.genogram_people WHERE patient_id = 'f3000000-0000-4000-8000-000000000001'$s$, 'rows=0');
SELECT pg_temp.run_case('outra clínica não vê relações', 'f2000000-0000-4000-8000-0000000000a2',
  $s$SELECT 1 FROM public.genogram_relationships WHERE patient_id = 'f3000000-0000-4000-8000-000000000001'$s$, 'rows=0');
SELECT pg_temp.run_case('outra clínica não vê ligações', 'f2000000-0000-4000-8000-0000000000a2',
  $s$SELECT 1 FROM public.timeline_event_people$s$, 'rows=0');
SELECT pg_temp.run_case('paciente de outra clínica não vê nada', 'f2000000-0000-4000-8000-0000000000b3',
  $s$SELECT 1 FROM public.genogram_people WHERE patient_id = 'f3000000-0000-4000-8000-000000000001'$s$, 'rows=0');

-- ===== 3. Escrita da paciente: criar =====
SELECT pg_temp.run_case('paciente cria pessoa não sensível (fica como autora)', 'f2000000-0000-4000-8000-0000000000b1',
  $s$INSERT INTO public.genogram_people (clinic_id, patient_id, full_name, relationship_to_patient)
     VALUES ('f1000000-0000-4000-8000-000000000001', 'f3000000-0000-4000-8000-000000000001', 'Nova Pessoa', 'friend')$s$, 'rows=1');
SELECT pg_temp.run_case('paciente cria pessoa com created_by nulo → autoria preenchida e editável', 'f2000000-0000-4000-8000-0000000000b1',
  $s$WITH n AS (INSERT INTO public.genogram_people (clinic_id, patient_id, full_name, relationship_to_patient, created_by)
       VALUES ('f1000000-0000-4000-8000-000000000001', 'f3000000-0000-4000-8000-000000000001', 'Nova 2', 'friend', NULL) RETURNING id, created_by)
     SELECT 1 FROM n WHERE created_by = 'f2000000-0000-4000-8000-0000000000b1'$s$, 'rows=1');
SELECT pg_temp.run_case('paciente NÃO cria pessoa sensível', 'f2000000-0000-4000-8000-0000000000b1',
  $s$INSERT INTO public.genogram_people (clinic_id, patient_id, full_name, relationship_to_patient, is_sensitive)
     VALUES ('f1000000-0000-4000-8000-000000000001', 'f3000000-0000-4000-8000-000000000001', 'Marcada', 'friend', true)$s$, 'err=42501');
SELECT pg_temp.run_case('paciente NÃO cria relação sensível', 'f2000000-0000-4000-8000-0000000000b1',
  $s$INSERT INTO public.genogram_relationships (clinic_id, patient_id, person_a_id, person_b_id, relationship_type, is_sensitive)
     VALUES ('f1000000-0000-4000-8000-000000000001', 'f3000000-0000-4000-8000-000000000001',
       'f4000000-0000-4000-8000-000000000001', 'f4000000-0000-4000-8000-000000000004', 'close', true)$s$, 'err=42501');
SELECT pg_temp.run_case('paciente cria relação comum', 'f2000000-0000-4000-8000-0000000000b1',
  $s$INSERT INTO public.genogram_relationships (clinic_id, patient_id, person_a_id, person_b_id, relationship_type)
     VALUES ('f1000000-0000-4000-8000-000000000001', 'f3000000-0000-4000-8000-000000000001',
       'f4000000-0000-4000-8000-000000000002', 'f4000000-0000-4000-8000-000000000001', 'neutral')$s$, 'rows=1');
SELECT pg_temp.run_case('paciente NÃO liga pessoa sensível (não a enxerga)', 'f2000000-0000-4000-8000-0000000000b1',
  $s$INSERT INTO public.genogram_relationships (clinic_id, patient_id, person_a_id, person_b_id, relationship_type)
     VALUES ('f1000000-0000-4000-8000-000000000001', 'f3000000-0000-4000-8000-000000000001',
       'f4000000-0000-4000-8000-000000000001', 'f4000000-0000-4000-8000-000000000003', 'close')$s$, 'err=P0001');
SELECT pg_temp.run_case('paciente NÃO cria pessoa para outro paciente', 'f2000000-0000-4000-8000-0000000000b1',
  $s$INSERT INTO public.genogram_people (clinic_id, patient_id, full_name, relationship_to_patient)
     VALUES ('f1000000-0000-4000-8000-000000000001', 'f3000000-0000-4000-8000-000000000002', 'Invasora', 'friend')$s$, 'err=P0001');

-- ===== 4. Escrita da paciente: editar =====
SELECT pg_temp.run_case('paciente edita a própria pessoa', 'f2000000-0000-4000-8000-0000000000b1',
  $s$UPDATE public.genogram_people SET full_name = 'Irma Editada', notes = 'nota dela' WHERE id = 'f4000000-0000-4000-8000-000000000004'$s$, 'rows=1');
SELECT pg_temp.run_case('paciente NÃO marca a própria pessoa como sensível', 'f2000000-0000-4000-8000-0000000000b1',
  $s$UPDATE public.genogram_people SET is_sensitive = true WHERE id = 'f4000000-0000-4000-8000-000000000004'$s$, 'err=42501');
SELECT pg_temp.run_case('paciente NÃO muda created_by da própria pessoa', 'f2000000-0000-4000-8000-0000000000b1',
  $s$UPDATE public.genogram_people SET created_by = 'f2000000-0000-4000-8000-0000000000a1' WHERE id = 'f4000000-0000-4000-8000-000000000004'$s$, 'err=42501');
SELECT pg_temp.run_case('paciente NÃO edita pessoa da equipe', 'f2000000-0000-4000-8000-0000000000b1',
  $s$UPDATE public.genogram_people SET full_name = 'Alterada', notes = 'x' WHERE id = 'f4000000-0000-4000-8000-000000000002'$s$, 'rows=0');
SELECT pg_temp.run_case('paciente NÃO desmarca pessoa sensível', 'f2000000-0000-4000-8000-0000000000b1',
  $s$UPDATE public.genogram_people SET is_sensitive = false WHERE id = 'f4000000-0000-4000-8000-000000000003'$s$, 'rows=0');
SELECT pg_temp.run_case('paciente NÃO desmarca a própria pessoa já marcada pela equipe', 'f2000000-0000-4000-8000-0000000000b1',
  $s$UPDATE public.genogram_people SET is_sensitive = false WHERE id = 'f4000000-0000-4000-8000-000000000005'$s$, 'rows=0');
SELECT pg_temp.run_case('paciente edita a própria relação', 'f2000000-0000-4000-8000-0000000000b1',
  $s$UPDATE public.genogram_relationships SET relationship_type = 'distant' WHERE id = 'f5000000-0000-4000-8000-000000000003'$s$, 'rows=1');
SELECT pg_temp.run_case('paciente NÃO marca a própria relação como sensível', 'f2000000-0000-4000-8000-0000000000b1',
  $s$UPDATE public.genogram_relationships SET is_sensitive = true WHERE id = 'f5000000-0000-4000-8000-000000000003'$s$, 'err=42501');
SELECT pg_temp.run_case('paciente NÃO edita relação da equipe', 'f2000000-0000-4000-8000-0000000000b1',
  $s$UPDATE public.genogram_relationships SET relationship_type = 'ruptured' WHERE id = 'f5000000-0000-4000-8000-000000000001'$s$, 'rows=0');
SELECT pg_temp.run_case('paciente NÃO desmarca relação sensível', 'f2000000-0000-4000-8000-0000000000b1',
  $s$UPDATE public.genogram_relationships SET is_sensitive = false WHERE id = 'f5000000-0000-4000-8000-000000000004'$s$, 'rows=0');
SELECT pg_temp.run_case('paciente 2 NÃO edita pessoa do paciente 1', 'f2000000-0000-4000-8000-0000000000b2',
  $s$UPDATE public.genogram_people SET full_name = 'x' WHERE id = 'f4000000-0000-4000-8000-000000000004'$s$, 'rows=0');

-- ===== 5. Exclusão lógica =====
SELECT pg_temp.run_case('paciente exclui a própria pessoa', 'f2000000-0000-4000-8000-0000000000b1',
  $s$SELECT public.delete_genogram_person('f4000000-0000-4000-8000-000000000004')$s$, 'rows=1');
SELECT pg_temp.run_case('paciente NÃO exclui pessoa da equipe', 'f2000000-0000-4000-8000-0000000000b1',
  $s$SELECT public.delete_genogram_person('f4000000-0000-4000-8000-000000000002')$s$, 'err=42501');
SELECT pg_temp.run_case('paciente NÃO exclui pessoa sensível (nem sabe que existe)', 'f2000000-0000-4000-8000-0000000000b1',
  $s$SELECT public.delete_genogram_person('f4000000-0000-4000-8000-000000000003')$s$, 'err=P0002');
SELECT pg_temp.run_case('paciente NÃO exclui a própria pessoa depois de marcada sensível', 'f2000000-0000-4000-8000-0000000000b1',
  $s$SELECT public.delete_genogram_person('f4000000-0000-4000-8000-000000000005')$s$, 'err=P0002');
SELECT pg_temp.run_case('paciente NÃO exclui a pessoa self', 'f2000000-0000-4000-8000-0000000000b1',
  $s$SELECT public.delete_genogram_person('f4000000-0000-4000-8000-000000000001')$s$, 'err=42501');
SELECT pg_temp.run_case('paciente 2 NÃO exclui pessoa do paciente 1', 'f2000000-0000-4000-8000-0000000000b2',
  $s$SELECT public.delete_genogram_person('f4000000-0000-4000-8000-000000000004')$s$, 'err=P0002');
SELECT pg_temp.run_case('paciente NÃO apaga linha por DELETE direto', 'f2000000-0000-4000-8000-0000000000b1',
  $s$DELETE FROM public.genogram_people WHERE id = 'f4000000-0000-4000-8000-000000000004'$s$, 'rows=0');
SELECT pg_temp.run_case('psicóloga exclui pessoa sensível', 'f2000000-0000-4000-8000-0000000000a1',
  $s$SELECT public.delete_genogram_person('f4000000-0000-4000-8000-000000000003')$s$, 'rows=1');
SELECT pg_temp.run_case('psicóloga exclui pessoa criada pela paciente', 'f2000000-0000-4000-8000-0000000000a1',
  $s$SELECT public.delete_genogram_person('f4000000-0000-4000-8000-000000000004')$s$, 'rows=1');
SELECT pg_temp.run_case('outra clínica NÃO exclui', 'f2000000-0000-4000-8000-0000000000a2',
  $s$SELECT public.delete_genogram_person('f4000000-0000-4000-8000-000000000002')$s$, 'err=P0002');

-- ===== 6. Equipe segue editando tudo =====
SELECT pg_temp.run_case('psicóloga marca pessoa como sensível', 'f2000000-0000-4000-8000-0000000000a1',
  $s$UPDATE public.genogram_people SET is_sensitive = true WHERE id = 'f4000000-0000-4000-8000-000000000002'$s$, 'rows=1');
SELECT pg_temp.run_case('psicóloga desmarca pessoa sensível', 'f2000000-0000-4000-8000-0000000000a1',
  $s$UPDATE public.genogram_people SET is_sensitive = false WHERE id = 'f4000000-0000-4000-8000-000000000003'$s$, 'rows=1');
SELECT pg_temp.run_case('psicóloga edita pessoa criada pela paciente', 'f2000000-0000-4000-8000-0000000000a1',
  $s$UPDATE public.genogram_people SET notes = 'nota clínica' WHERE id = 'f4000000-0000-4000-8000-000000000004'$s$, 'rows=1');
SELECT pg_temp.run_case('psicóloga cria pessoa sensível', 'f2000000-0000-4000-8000-0000000000a1',
  $s$INSERT INTO public.genogram_people (clinic_id, patient_id, full_name, relationship_to_patient, is_sensitive)
     VALUES ('f1000000-0000-4000-8000-000000000001', 'f3000000-0000-4000-8000-000000000001', 'Sens Equipe', 'friend', true)$s$, 'rows=1');
SELECT pg_temp.run_case('psicóloga edita e marca relação sensível', 'f2000000-0000-4000-8000-0000000000a1',
  $s$UPDATE public.genogram_relationships SET is_sensitive = true, relationship_type = 'ruptured' WHERE id = 'f5000000-0000-4000-8000-000000000003'$s$, 'rows=1');
SELECT pg_temp.run_case('outra clínica NÃO edita pessoa', 'f2000000-0000-4000-8000-0000000000a2',
  $s$UPDATE public.genogram_people SET full_name = 'x' WHERE id = 'f4000000-0000-4000-8000-000000000002'$s$, 'rows=0');

-- ===== 7. Ligações evento-pessoa (paciente) =====
SELECT pg_temp.run_case('paciente liga a própria pessoa ao evento', 'f2000000-0000-4000-8000-0000000000b1',
  $s$INSERT INTO public.timeline_event_people (clinic_id, patient_id, event_id, person_id)
     VALUES ('f1000000-0000-4000-8000-000000000001', 'f3000000-0000-4000-8000-000000000001',
       'f6000000-0000-4000-8000-000000000001', 'f4000000-0000-4000-8000-000000000001')$s$, 'rows=1');
SELECT pg_temp.run_case('paciente NÃO liga pessoa sensível ao evento', 'f2000000-0000-4000-8000-0000000000b1',
  $s$INSERT INTO public.timeline_event_people (clinic_id, patient_id, event_id, person_id)
     VALUES ('f1000000-0000-4000-8000-000000000001', 'f3000000-0000-4000-8000-000000000001',
       'f6000000-0000-4000-8000-000000000001', 'f4000000-0000-4000-8000-000000000003')$s$, 'err=P0001');
SELECT pg_temp.run_case('paciente NÃO remove ligação com pessoa sensível', 'f2000000-0000-4000-8000-0000000000b1',
  $s$DELETE FROM public.timeline_event_people WHERE id = 'f7000000-0000-4000-8000-000000000002'$s$, 'rows=0');

-- ===== 9. Ciclo 1: self, ligações e notes =====
SELECT pg_temp.run_case('paciente edita a pessoa self (gênero/ano) mesmo sem autoria', 'f2000000-0000-4000-8000-0000000000b2',
  $s$UPDATE public.genogram_people SET gender = 'female', birth_year = 1990 WHERE id = 'f4000000-0000-4000-8000-000000000008'$s$, 'rows=1');
SELECT pg_temp.run_case('paciente edita a pessoa self criada por ela', 'f2000000-0000-4000-8000-0000000000b1',
  $s$UPDATE public.genogram_people SET gender = 'male' WHERE id = 'f4000000-0000-4000-8000-000000000001'$s$, 'rows=1');
SELECT pg_temp.run_case('paciente NÃO marca a self como sensível', 'f2000000-0000-4000-8000-0000000000b2',
  $s$UPDATE public.genogram_people SET is_sensitive = true WHERE id = 'f4000000-0000-4000-8000-000000000008'$s$, 'err=42501');
SELECT pg_temp.run_case('paciente NÃO troca o vínculo da self', 'f2000000-0000-4000-8000-0000000000b2',
  $s$UPDATE public.genogram_people SET relationship_to_patient = 'mother' WHERE id = 'f4000000-0000-4000-8000-000000000008'$s$, 'err=42501');
SELECT pg_temp.run_case('paciente NÃO exclui a self sem autoria', 'f2000000-0000-4000-8000-0000000000b2',
  $s$SELECT public.delete_genogram_person('f4000000-0000-4000-8000-000000000008')$s$, 'err=42501');
SELECT pg_temp.run_case('paciente 1 NÃO edita a self do paciente 2', 'f2000000-0000-4000-8000-0000000000b1',
  $s$UPDATE public.genogram_people SET gender = 'male' WHERE id = 'f4000000-0000-4000-8000-000000000008'$s$, 'rows=0');
SELECT pg_temp.run_case('paciente 2 edita a própria pessoa comum', 'f2000000-0000-4000-8000-0000000000b2',
  $s$UPDATE public.genogram_people SET full_name = 'x' WHERE id = 'f4000000-0000-4000-8000-000000000006'$s$, 'rows=1');
SELECT pg_temp.run_case('paciente apaga ligação criada por ela', 'f2000000-0000-4000-8000-0000000000b1',
  $s$DELETE FROM public.timeline_event_people WHERE id = 'f7000000-0000-4000-8000-000000000003'$s$, 'rows=1');
SELECT pg_temp.run_case('paciente NÃO apaga ligação criada pela equipe', 'f2000000-0000-4000-8000-0000000000b1',
  $s$DELETE FROM public.timeline_event_people WHERE id = 'f7000000-0000-4000-8000-000000000001'$s$, 'rows=0');
SELECT pg_temp.run_case('psicóloga apaga ligação da paciente e da equipe', 'f2000000-0000-4000-8000-0000000000a1',
  $s$DELETE FROM public.timeline_event_people WHERE id IN ('f7000000-0000-4000-8000-000000000001','f7000000-0000-4000-8000-000000000003')$s$, 'rows=2');
SELECT pg_temp.run_case('ligação nova da paciente nasce com autoria dela (created_by NULL vira ela)', 'f2000000-0000-4000-8000-0000000000b1',
  $s$WITH n AS (INSERT INTO public.timeline_event_people (clinic_id, patient_id, event_id, person_id, created_by)
       VALUES ('f1000000-0000-4000-8000-000000000001', 'f3000000-0000-4000-8000-000000000001',
         'f6000000-0000-4000-8000-000000000001', 'f4000000-0000-4000-8000-000000000001', NULL) RETURNING id, created_by)
     SELECT 1 FROM n WHERE created_by = 'f2000000-0000-4000-8000-0000000000b1'$s$, 'rows=1');
SELECT pg_temp.run_case('outra clínica NÃO apaga ligação', 'f2000000-0000-4000-8000-0000000000a2',
  $s$DELETE FROM public.timeline_event_people WHERE id = 'f7000000-0000-4000-8000-000000000001'$s$, 'rows=0');

-- notes: leitura só pela função
SELECT pg_temp.run_case('paciente: linhas dela com notes (2 com texto + 2 locked)', 'f2000000-0000-4000-8000-0000000000b1',
  $s$SELECT * FROM public.get_genogram_notes('f3000000-0000-4000-8000-000000000001')$s$, 'rows=4');
SELECT pg_temp.run_case('paciente: notes da equipe e sensíveis não vêm', 'f2000000-0000-4000-8000-0000000000b1',
  $s$SELECT * FROM public.get_genogram_notes('f3000000-0000-4000-8000-000000000001')
     WHERE notes IN ('N-mae-equipe','N-tio-sensivel','N-prima-sensivel','R1-equipe','R4-sensivel','R5-pessoa-sensivel','N-equipe-em-linha-paciente','N-legado-autor-desconhecido')$s$, 'rows=0');
SELECT pg_temp.run_case('paciente: lê as notes dela', 'f2000000-0000-4000-8000-0000000000b1',
  $s$SELECT * FROM public.get_genogram_notes('f3000000-0000-4000-8000-000000000001')
     WHERE notes IN ('N-irma-paciente','R3-paciente')$s$, 'rows=2');
SELECT pg_temp.run_case('psicóloga: todas as notes (6 pessoas + 4 relações, inclusive sensíveis)', 'f2000000-0000-4000-8000-0000000000a1',
  $s$SELECT * FROM public.get_genogram_notes('f3000000-0000-4000-8000-000000000001')$s$, 'rows=10');
SELECT pg_temp.run_case('psicóloga de outra clínica: nada', 'f2000000-0000-4000-8000-0000000000a2',
  $s$SELECT * FROM public.get_genogram_notes('f3000000-0000-4000-8000-000000000001')$s$, 'rows=0');
SELECT pg_temp.run_case('paciente de outro paciente: nada', 'f2000000-0000-4000-8000-0000000000b2',
  $s$SELECT * FROM public.get_genogram_notes('f3000000-0000-4000-8000-000000000001')$s$, 'rows=0');
SELECT pg_temp.run_case('paciente de outra clínica: nada', 'f2000000-0000-4000-8000-0000000000b3',
  $s$SELECT * FROM public.get_genogram_notes('f3000000-0000-4000-8000-000000000001')$s$, 'rows=0');
SELECT pg_temp.run_case('paciente 1 pedindo notes do paciente 2: nada', 'f2000000-0000-4000-8000-0000000000b1',
  $s$SELECT * FROM public.get_genogram_notes('f3000000-0000-4000-8000-000000000002')$s$, 'rows=0');
SELECT pg_temp.run_case('usuário sem papel/sem sessão: nada', '00000000-0000-0000-0000-000000000000',
  $s$SELECT * FROM public.get_genogram_notes('f3000000-0000-4000-8000-000000000001')$s$, 'rows=0');
\if :m2
SELECT pg_temp.run_case('SELECT direto de notes (pessoas) negado, inclusive à psicóloga', 'f2000000-0000-4000-8000-0000000000a1',
  $s$SELECT notes FROM public.genogram_people$s$, 'err=42501');
SELECT pg_temp.run_case('SELECT direto de notes (relações) negado à paciente', 'f2000000-0000-4000-8000-0000000000b1',
  $s$SELECT notes FROM public.genogram_relationships$s$, 'err=42501');
SELECT pg_temp.run_case('select * em genogram_people negado', 'f2000000-0000-4000-8000-0000000000a1',
  $s$SELECT * FROM public.genogram_people$s$, 'err=42501');
SELECT pg_temp.run_case('RETURNING notes negado à paciente', 'f2000000-0000-4000-8000-0000000000b1',
  $s$UPDATE public.genogram_people SET notes = 'x' WHERE id = 'f4000000-0000-4000-8000-000000000004' RETURNING notes$s$, 'err=42501');
\else
SELECT pg_temp.run_case('M1 sozinha: select * em genogram_people segue funcionando (app antigo)', 'f2000000-0000-4000-8000-0000000000a1',
  $s$SELECT * FROM public.genogram_people$s$, 'rows=10');
SELECT pg_temp.run_case('M1 sozinha: select * de relações funciona', 'f2000000-0000-4000-8000-0000000000b1',
  $s$SELECT * FROM public.genogram_relationships$s$, 'rows=2');
SELECT pg_temp.run_case('M1 sozinha: notes diretas seguem legíveis', 'f2000000-0000-4000-8000-0000000000a1',
  $s$SELECT notes FROM public.genogram_people WHERE notes IS NOT NULL$s$, 'rows=8');
SELECT pg_temp.run_case('M1 sozinha: UPDATE ... RETURNING * da paciente funciona', 'f2000000-0000-4000-8000-0000000000b1',
  $s$UPDATE public.genogram_people SET full_name = 'Irma' WHERE id = 'f4000000-0000-4000-8000-000000000004' RETURNING *$s$, 'rows=1');
\endif
SELECT pg_temp.run_case('psicóloga grava notes (UPDATE sem RETURNING de notes)', 'f2000000-0000-4000-8000-0000000000a1',
  $s$UPDATE public.genogram_people SET notes = 'nova nota clínica' WHERE id = 'f4000000-0000-4000-8000-000000000002'$s$, 'rows=1');
SELECT pg_temp.run_case('psicóloga grava notes de relação', 'f2000000-0000-4000-8000-0000000000a1',
  $s$UPDATE public.genogram_relationships SET notes = 'nota' WHERE id = 'f5000000-0000-4000-8000-000000000001'$s$, 'rows=1');
SELECT pg_temp.run_case('paciente grava notes na própria relação', 'f2000000-0000-4000-8000-0000000000b1',
  $s$UPDATE public.genogram_relationships SET notes = 'minha nota' WHERE id = 'f5000000-0000-4000-8000-000000000003'$s$, 'rows=1');
SELECT pg_temp.run_case('paciente cria pessoa com notes (INSERT sem RETURNING de notes)', 'f2000000-0000-4000-8000-0000000000b1',
  $s$INSERT INTO public.genogram_people (clinic_id, patient_id, full_name, relationship_to_patient, notes)
     VALUES ('f1000000-0000-4000-8000-000000000001', 'f3000000-0000-4000-8000-000000000001', 'Com Nota', 'friend', 'n')$s$, 'rows=1');

DO $$
DECLARE t text; c text;
BEGIN
  IF current_setting('gs.m2') = '1' THEN
    -- toda coluna, exceto notes, segue legível; notes não
    FOREACH t IN ARRAY ARRAY['genogram_people','genogram_relationships'] LOOP
      FOR c IN SELECT column_name FROM information_schema.columns WHERE table_schema='public' AND table_name=t LOOP
        IF c = 'notes' THEN
          IF has_column_privilege('authenticated', 'public.'||t, c, 'SELECT') OR has_column_privilege('anon', 'public.'||t, c, 'SELECT') THEN
            RAISE EXCEPTION 'FALHA: %.notes legível diretamente', t;
          END IF;
        ELSIF NOT has_column_privilege('authenticated', 'public.'||t, c, 'SELECT') THEN
          RAISE EXCEPTION 'FALHA: coluna %.% sem GRANT SELECT (coluna nova precisa de grant)', t, c;
        END IF;
      END LOOP;
    END LOOP;
  ELSIF NOT has_table_privilege('authenticated','public.genogram_people','SELECT')
     OR NOT has_column_privilege('authenticated','public.genogram_people','notes','SELECT') THEN
    RAISE EXCEPTION 'FALHA: M1 sozinha não deve mexer no SELECT';
  END IF;
  IF has_function_privilege('anon', 'public.get_genogram_notes(uuid)', 'EXECUTE')
     OR NOT has_function_privilege('authenticated', 'public.get_genogram_notes(uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'FALHA: grants de get_genogram_notes';
  END IF;
  IF NOT (SELECT prosecdef FROM pg_proc WHERE oid = 'public.get_genogram_notes(uuid)'::regprocedure)
     OR NOT (SELECT 'search_path=public' = ANY(proconfig) FROM pg_proc WHERE oid = 'public.get_genogram_notes(uuid)'::regprocedure) THEN
    RAISE EXCEPTION 'FALHA: get_genogram_notes deve ser SECURITY DEFINER com search_path fixo';
  END IF;
  IF has_function_privilege('authenticated', 'public.guard_timeline_event_people_patient_insert()', 'EXECUTE') THEN
    RAISE EXCEPTION 'FALHA: trigger de ligação exposta';
  END IF;
  UPDATE _gs SET passed = passed + 3;
END $$;

SELECT pg_temp.run_case('paciente edita a pessoa gravada como Paciente (valor do app) sem autoria', 'f2000000-0000-4000-8000-0000000000b2',
  $s$UPDATE public.genogram_people SET gender = 'female' WHERE id = 'f4000000-0000-4000-8000-000000000009'$s$, 'rows=1');
SELECT pg_temp.run_case('paciente NÃO marca a Paciente como sensível', 'f2000000-0000-4000-8000-0000000000b2',
  $s$UPDATE public.genogram_people SET is_sensitive = true WHERE id = 'f4000000-0000-4000-8000-000000000009'$s$, 'err=42501');
SELECT pg_temp.run_case('paciente NÃO troca o vínculo da Paciente', 'f2000000-0000-4000-8000-0000000000b2',
  $s$UPDATE public.genogram_people SET relationship_to_patient = 'mother' WHERE id = 'f4000000-0000-4000-8000-000000000009'$s$, 'err=42501');
SELECT pg_temp.run_case('paciente NÃO exclui a Paciente', 'f2000000-0000-4000-8000-0000000000b2',
  $s$SELECT public.delete_genogram_person('f4000000-0000-4000-8000-000000000009')$s$, 'err=42501');

-- ===== 10. Ciclo 1 (etapa 2): autoria da nota =====
SELECT pg_temp.run_case('paciente: nota da equipe em linha dela vem locked e sem texto', 'f2000000-0000-4000-8000-0000000000b1',
  $s$SELECT * FROM public.get_genogram_notes('f3000000-0000-4000-8000-000000000001') WHERE locked AND notes IS NULL AND id = 'f4000000-0000-4000-8000-00000000000a'$s$, 'rows=1');
SELECT pg_temp.run_case('paciente: só as 2 linhas locked (nota da equipe e nota histórica)', 'f2000000-0000-4000-8000-0000000000b1',
  $s$SELECT * FROM public.get_genogram_notes('f3000000-0000-4000-8000-000000000001') WHERE locked$s$, 'rows=2');
SELECT pg_temp.run_case('psicóloga: nada vem locked', 'f2000000-0000-4000-8000-0000000000a1',
  $s$SELECT * FROM public.get_genogram_notes('f3000000-0000-4000-8000-000000000001') WHERE locked$s$, 'rows=0');
SELECT pg_temp.run_case('paciente 2: nota própria na pessoa Paciente lida; nota da equipe na self vem locked', 'f2000000-0000-4000-8000-0000000000b2',
  $s$SELECT * FROM public.get_genogram_notes('f3000000-0000-4000-8000-000000000002') WHERE (notes = 'N-paciente-propria' AND NOT locked) OR (locked AND notes IS NULL AND id = 'f4000000-0000-4000-8000-000000000008')$s$, 'rows=2');
SELECT pg_temp.run_case('psicóloga grava nota: autora = ela', 'f2000000-0000-4000-8000-0000000000a1',
  $s$WITH u AS (UPDATE public.genogram_people SET notes = 'clinica' WHERE id = 'f4000000-0000-4000-8000-000000000004' RETURNING notes_written_by)
     SELECT 1 FROM u WHERE notes_written_by = 'f2000000-0000-4000-8000-0000000000a1'$s$, 'rows=1');
SELECT pg_temp.run_case('paciente grava nota na linha dela: autora = ela', 'f2000000-0000-4000-8000-0000000000b1',
  $s$WITH u AS (UPDATE public.genogram_people SET notes = 'minha' WHERE id = 'f4000000-0000-4000-8000-000000000004' RETURNING notes_written_by)
     SELECT 1 FROM u WHERE notes_written_by = 'f2000000-0000-4000-8000-0000000000b1'$s$, 'rows=1');
SELECT pg_temp.run_case('paciente NÃO sobrescreve nota da equipe em linha dela', 'f2000000-0000-4000-8000-0000000000b1',
  $s$UPDATE public.genogram_people SET notes = 'apaguei' WHERE id = 'f4000000-0000-4000-8000-00000000000a'$s$, 'err=42501');
SELECT pg_temp.run_case('paciente NÃO apaga (null) nota da equipe em linha dela', 'f2000000-0000-4000-8000-0000000000b1',
  $s$UPDATE public.genogram_people SET notes = NULL WHERE id = 'f4000000-0000-4000-8000-00000000000a'$s$, 'err=42501');
SELECT pg_temp.run_case('paciente edita outros campos da linha sem tocar a nota da equipe', 'f2000000-0000-4000-8000-0000000000b1',
  $s$WITH u AS (UPDATE public.genogram_people SET full_name = 'Renomeada' WHERE id = 'f4000000-0000-4000-8000-00000000000a' RETURNING notes_written_by)
     SELECT 1 FROM u WHERE notes_written_by = 'f2000000-0000-4000-8000-0000000000a1'$s$, 'rows=1');
SELECT pg_temp.run_case('paciente 2 NÃO sobrescreve a nota da equipe na pessoa self', 'f2000000-0000-4000-8000-0000000000b2',
  $s$UPDATE public.genogram_people SET notes = 'x' WHERE id = 'f4000000-0000-4000-8000-000000000008'$s$, 'err=42501');
SELECT pg_temp.run_case('paciente 2 edita a própria nota na pessoa Paciente', 'f2000000-0000-4000-8000-0000000000b2',
  $s$UPDATE public.genogram_people SET notes = 'atualizada' WHERE id = 'f4000000-0000-4000-8000-000000000009'$s$, 'rows=1');
SELECT pg_temp.run_case('paciente NÃO forja notes_written_by', 'f2000000-0000-4000-8000-0000000000b1',
  $s$WITH u AS (UPDATE public.genogram_people SET notes_written_by = 'f2000000-0000-4000-8000-0000000000a1' WHERE id = 'f4000000-0000-4000-8000-000000000004' RETURNING notes_written_by)
     SELECT 1 FROM u WHERE notes_written_by = 'f2000000-0000-4000-8000-0000000000b1'$s$, 'rows=1');
SELECT pg_temp.run_case('INSERT da paciente com notes_written_by forjado: vira ela', 'f2000000-0000-4000-8000-0000000000b1',
  $s$WITH n AS (INSERT INTO public.genogram_people (clinic_id, patient_id, full_name, relationship_to_patient, notes, notes_written_by)
       VALUES ('f1000000-0000-4000-8000-000000000001', 'f3000000-0000-4000-8000-000000000001', 'Com nota', 'friend', 'n', 'f2000000-0000-4000-8000-0000000000a1') RETURNING notes_written_by)
     SELECT 1 FROM n WHERE notes_written_by = 'f2000000-0000-4000-8000-0000000000b1'$s$, 'rows=1');
SELECT pg_temp.run_case('INSERT sem notes: sem autor', 'f2000000-0000-4000-8000-0000000000b1',
  $s$WITH n AS (INSERT INTO public.genogram_people (clinic_id, patient_id, full_name, relationship_to_patient)
       VALUES ('f1000000-0000-4000-8000-000000000001', 'f3000000-0000-4000-8000-000000000001', 'Sem nota', 'friend') RETURNING notes_written_by)
     SELECT 1 FROM n WHERE notes_written_by IS NULL$s$, 'rows=1');
SELECT pg_temp.run_case('psicóloga renomeia sem mexer na nota: autoria da nota fica', 'f2000000-0000-4000-8000-0000000000a1',
  $s$WITH u AS (UPDATE public.genogram_people SET full_name = 'X' WHERE id = 'f4000000-0000-4000-8000-00000000000a' RETURNING notes_written_by)
     SELECT 1 FROM u WHERE notes_written_by = 'f2000000-0000-4000-8000-0000000000a1'$s$, 'rows=1');
SELECT pg_temp.run_case('psicóloga apaga a nota: sem autor', 'f2000000-0000-4000-8000-0000000000a1',
  $s$WITH u AS (UPDATE public.genogram_people SET notes = NULL WHERE id = 'f4000000-0000-4000-8000-00000000000a' RETURNING notes_written_by)
     SELECT 1 FROM u WHERE notes_written_by IS NULL$s$, 'rows=1');
SELECT pg_temp.run_case('relação: psicóloga grava nota, autora = ela', 'f2000000-0000-4000-8000-0000000000a1',
  $s$WITH u AS (UPDATE public.genogram_relationships SET notes = 'rel' WHERE id = 'f5000000-0000-4000-8000-000000000003' RETURNING notes_written_by)
     SELECT 1 FROM u WHERE notes_written_by = 'f2000000-0000-4000-8000-0000000000a1'$s$, 'rows=1');
SELECT pg_temp.run_case('relação: paciente grava nota na própria relação, autora = ela', 'f2000000-0000-4000-8000-0000000000b1',
  $s$WITH u AS (UPDATE public.genogram_relationships SET notes = 'minha rel' WHERE id = 'f5000000-0000-4000-8000-000000000003' RETURNING notes_written_by)
     SELECT 1 FROM u WHERE notes_written_by = 'f2000000-0000-4000-8000-0000000000b1'$s$, 'rows=1');

-- ===== 11. Legado fail-closed (autoria da nota desconhecida) =====
SELECT pg_temp.run_case('legado: paciente vê a linha dela como locked, sem texto', 'f2000000-0000-4000-8000-0000000000b1',
  $s$SELECT * FROM public.get_genogram_notes('f3000000-0000-4000-8000-000000000001') WHERE locked AND notes IS NULL AND id = 'f4000000-0000-4000-8000-00000000000b'$s$, 'rows=1');
SELECT pg_temp.run_case('legado: paciente NÃO sobrescreve a nota histórica', 'f2000000-0000-4000-8000-0000000000b1',
  $s$UPDATE public.genogram_people SET notes = 'sobrescrevi' WHERE id = 'f4000000-0000-4000-8000-00000000000b'$s$, 'err=42501');
SELECT pg_temp.run_case('legado: paciente NÃO apaga a nota histórica', 'f2000000-0000-4000-8000-0000000000b1',
  $s$UPDATE public.genogram_people SET notes = NULL WHERE id = 'f4000000-0000-4000-8000-00000000000b'$s$, 'err=42501');
SELECT pg_temp.run_case('legado: paciente edita o resto da linha sem tocar a nota', 'f2000000-0000-4000-8000-0000000000b1',
  $s$UPDATE public.genogram_people SET full_name = 'Outro nome' WHERE id = 'f4000000-0000-4000-8000-00000000000b'$s$, 'rows=1');
SELECT pg_temp.run_case('legado: psicóloga lê o texto histórico', 'f2000000-0000-4000-8000-0000000000a1',
  $s$SELECT * FROM public.get_genogram_notes('f3000000-0000-4000-8000-000000000001') WHERE notes = 'N-legado-autor-desconhecido' AND NOT locked$s$, 'rows=1');
SELECT pg_temp.run_case('legado: psicóloga reescreve e passa a ser a autora', 'f2000000-0000-4000-8000-0000000000a1',
  $s$WITH u AS (UPDATE public.genogram_people SET notes = 'revisada' WHERE id = 'f4000000-0000-4000-8000-00000000000b' RETURNING notes_written_by)
     SELECT 1 FROM u WHERE notes_written_by = 'f2000000-0000-4000-8000-0000000000a1'$s$, 'rows=1');

-- ===== 8. Catálogo =====
DO $$
BEGIN
  IF has_function_privilege('anon', 'public.delete_genogram_person(uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'FALHA: anon executa delete_genogram_person';
  END IF;
  IF NOT has_function_privilege('authenticated', 'public.delete_genogram_person(uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'FALHA: authenticated sem EXECUTE em delete_genogram_person';
  END IF;
  IF has_function_privilege('anon', 'public.guard_genogram_patient_writes()', 'EXECUTE')
     OR has_function_privilege('authenticated', 'public.guard_genogram_patient_writes()', 'EXECUTE') THEN
    RAISE EXCEPTION 'FALHA: trigger guard_genogram_patient_writes exposta';
  END IF;
  IF (SELECT count(*) FROM pg_trigger WHERE tgname IN ('trg_genogram_people_guard_patient','trg_genogram_relationships_guard_patient') AND NOT tgisinternal) <> 2 THEN
    RAISE EXCEPTION 'FALHA: triggers de guarda ausentes';
  END IF;
  UPDATE _gs SET passed = passed + 4;
END $$;

SELECT 'OK: ' || passed || ' verificações do genograma sensível' AS resultado FROM _gs;
ROLLBACK;
