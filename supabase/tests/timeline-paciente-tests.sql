-- Linha do tempo: paciente só vê/edita o que criou ou o que foi compartilhado
-- (migration 20261206120200_timeline_paciente_so_proprio.sql). Stack LOCAL apenas; tudo em uma
-- transação que termina em ROLLBACK; dados fictícios. Papel testado via SET LOCAL ROLE + claims.
-- Rodar: docker exec -i supabase_db_App_Clinica_Psicologia psql -U postgres -v ON_ERROR_STOP=1 < supabase/tests/timeline-paciente-tests.sql
-- Roundtrip: supabase/tests/timeline-paciente-roundtrip.sh
BEGIN;

INSERT INTO public.clinics (id, name) VALUES ('d1000000-0000-4000-8000-000000000001', 'Clinica Timeline A'), ('d1000000-0000-4000-8000-000000000002', 'Clinica Timeline B');

INSERT INTO auth.users (instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
  confirmation_token, recovery_token, email_change_token_new, email_change,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at)
SELECT '00000000-0000-0000-0000-000000000000', ('d2000000-0000-4000-8000-0000000000' || n)::uuid,
  'authenticated', 'authenticated', 'tl-' || n || '@esquemacore.test', crypt('TimelineTest2026!', gen_salt('bf')),
  timezone('utc', now()), '', '', '', '', '{"provider":"email","providers":["email"]}'::jsonb, '{}'::jsonb,
  timezone('utc', now()), timezone('utc', now())
FROM unnest(ARRAY['a1','a2','b1','b2','b3']) AS n;
-- a1 psicóloga A · a2 psicóloga B · b1 paciente 1 (A) · b2 paciente 2 (A) · b3 paciente da clínica B

INSERT INTO public.profiles (id, clinic_id, full_name, email, role, is_active) VALUES
  ('d2000000-0000-4000-8000-0000000000a1', 'd1000000-0000-4000-8000-000000000001', 'Psi A', 'tl-a1@esquemacore.test', 'psychologist', true),
  ('d2000000-0000-4000-8000-0000000000a2', 'd1000000-0000-4000-8000-000000000002', 'Psi B', 'tl-a2@esquemacore.test', 'psychologist', true),
  ('d2000000-0000-4000-8000-0000000000b1', 'd1000000-0000-4000-8000-000000000001', 'Pac 1', 'tl-b1@esquemacore.test', 'patient', true),
  ('d2000000-0000-4000-8000-0000000000b2', 'd1000000-0000-4000-8000-000000000001', 'Pac 2', 'tl-b2@esquemacore.test', 'patient', true),
  ('d2000000-0000-4000-8000-0000000000b3', 'd1000000-0000-4000-8000-000000000002', 'Pac B', 'tl-b3@esquemacore.test', 'patient', true)
ON CONFLICT (id) DO UPDATE SET clinic_id = EXCLUDED.clinic_id, role = EXCLUDED.role, is_active = true;

INSERT INTO public.patients (id, clinic_id, profile_id, responsible_psychologist_id, full_name, birth_date) VALUES
  ('d3000000-0000-4000-8000-000000000001', 'd1000000-0000-4000-8000-000000000001', 'd2000000-0000-4000-8000-0000000000b1', 'd2000000-0000-4000-8000-0000000000a1', 'Pac Ficticio 1', '1990-01-01'),
  ('d3000000-0000-4000-8000-000000000002', 'd1000000-0000-4000-8000-000000000001', 'd2000000-0000-4000-8000-0000000000b2', 'd2000000-0000-4000-8000-0000000000a1', 'Pac Ficticio 2', '1991-01-01'),
  ('d3000000-0000-4000-8000-000000000003', 'd1000000-0000-4000-8000-000000000002', 'd2000000-0000-4000-8000-0000000000b3', 'd2000000-0000-4000-8000-0000000000a2', 'Pac Ficticio B', '1992-01-01');

-- Eventos do paciente 1: e1 da paciente · e2 da equipe (não compartilhado) · e3 da equipe
-- compartilhado · e4 da equipe sensível e compartilhado · e5 da paciente, depois marcado sensível ·
-- e6 legado sem autor. e7 paciente 2 (da paciente 2) · e8 clínica B.
INSERT INTO public.patient_timeline_events (id, clinic_id, patient_id, created_by, title, is_sensitive, shared_with_patient) VALUES
  ('d6000000-0000-4000-8000-000000000001', 'd1000000-0000-4000-8000-000000000001', 'd3000000-0000-4000-8000-000000000001', 'd2000000-0000-4000-8000-0000000000b1', 'E1 propria', false, false),
  ('d6000000-0000-4000-8000-000000000002', 'd1000000-0000-4000-8000-000000000001', 'd3000000-0000-4000-8000-000000000001', 'd2000000-0000-4000-8000-0000000000a1', 'E2 equipe nao compartilhado', false, false),
  ('d6000000-0000-4000-8000-000000000003', 'd1000000-0000-4000-8000-000000000001', 'd3000000-0000-4000-8000-000000000001', 'd2000000-0000-4000-8000-0000000000a1', 'E3 equipe compartilhado', false, true),
  ('d6000000-0000-4000-8000-000000000004', 'd1000000-0000-4000-8000-000000000001', 'd3000000-0000-4000-8000-000000000001', 'd2000000-0000-4000-8000-0000000000a1', 'E4 equipe sensivel compartilhado', true, true),
  ('d6000000-0000-4000-8000-000000000005', 'd1000000-0000-4000-8000-000000000001', 'd3000000-0000-4000-8000-000000000001', 'd2000000-0000-4000-8000-0000000000b1', 'E5 propria marcada sensivel', true, false),
  ('d6000000-0000-4000-8000-000000000006', 'd1000000-0000-4000-8000-000000000001', 'd3000000-0000-4000-8000-000000000001', NULL, 'E6 legado sem autor', false, false),
  ('d6000000-0000-4000-8000-000000000007', 'd1000000-0000-4000-8000-000000000001', 'd3000000-0000-4000-8000-000000000002', 'd2000000-0000-4000-8000-0000000000b2', 'E7 outro paciente', false, false),
  ('d6000000-0000-4000-8000-000000000008', 'd1000000-0000-4000-8000-000000000002', 'd3000000-0000-4000-8000-000000000003', 'd2000000-0000-4000-8000-0000000000a2', 'E8 outra clinica', false, false);

-- Pessoas do paciente 1: p1 mãe (equipe), p2 tio sensível (equipe), p3 irmã (paciente)
INSERT INTO public.genogram_people (id, clinic_id, patient_id, created_by, full_name, relationship_to_patient, is_sensitive) VALUES
  ('d4000000-0000-4000-8000-000000000001', 'd1000000-0000-4000-8000-000000000001', 'd3000000-0000-4000-8000-000000000001', 'd2000000-0000-4000-8000-0000000000a1', 'Mae Equipe', 'mother', false),
  ('d4000000-0000-4000-8000-000000000002', 'd1000000-0000-4000-8000-000000000001', 'd3000000-0000-4000-8000-000000000001', 'd2000000-0000-4000-8000-0000000000a1', 'Tio Sensivel', 'uncle', true),
  ('d4000000-0000-4000-8000-000000000003', 'd1000000-0000-4000-8000-000000000001', 'd3000000-0000-4000-8000-000000000001', 'd2000000-0000-4000-8000-0000000000b1', 'Irma Paciente', 'sister', false);
-- Ligações: l1 e3-p1 (equipe) · l2 e2-p1 (evento oculto) · l3 e1-p3 (da paciente) · l4 e1-p2 (pessoa sensível)
INSERT INTO public.timeline_event_people (id, clinic_id, patient_id, event_id, person_id, created_by) VALUES
  ('d7000000-0000-4000-8000-000000000001', 'd1000000-0000-4000-8000-000000000001', 'd3000000-0000-4000-8000-000000000001', 'd6000000-0000-4000-8000-000000000003', 'd4000000-0000-4000-8000-000000000001', 'd2000000-0000-4000-8000-0000000000a1'),
  ('d7000000-0000-4000-8000-000000000002', 'd1000000-0000-4000-8000-000000000001', 'd3000000-0000-4000-8000-000000000001', 'd6000000-0000-4000-8000-000000000002', 'd4000000-0000-4000-8000-000000000001', 'd2000000-0000-4000-8000-0000000000a1'),
  ('d7000000-0000-4000-8000-000000000003', 'd1000000-0000-4000-8000-000000000001', 'd3000000-0000-4000-8000-000000000001', 'd6000000-0000-4000-8000-000000000001', 'd4000000-0000-4000-8000-000000000003', 'd2000000-0000-4000-8000-0000000000b1'),
  ('d7000000-0000-4000-8000-000000000004', 'd1000000-0000-4000-8000-000000000001', 'd3000000-0000-4000-8000-000000000001', 'd6000000-0000-4000-8000-000000000001', 'd4000000-0000-4000-8000-000000000002', 'd2000000-0000-4000-8000-0000000000a1');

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


-- ===== 1. Leitura: paciente 1 =====
SELECT pg_temp.run_case('paciente lê só o próprio e o compartilhado', 'd2000000-0000-4000-8000-0000000000b1',
  $s$SELECT 1 FROM public.patient_timeline_events$s$, 'rows=2');
SELECT pg_temp.run_case('paciente não lê evento da equipe não compartilhado', 'd2000000-0000-4000-8000-0000000000b1',
  $s$SELECT 1 FROM public.patient_timeline_events WHERE id = 'd6000000-0000-4000-8000-000000000002'$s$, 'rows=0');
SELECT pg_temp.run_case('paciente não lê evento sensível da equipe mesmo compartilhado', 'd2000000-0000-4000-8000-0000000000b1',
  $s$SELECT 1 FROM public.patient_timeline_events WHERE id = 'd6000000-0000-4000-8000-000000000004'$s$, 'rows=0');
SELECT pg_temp.run_case('paciente não lê o próprio evento depois de marcado sensível', 'd2000000-0000-4000-8000-0000000000b1',
  $s$SELECT 1 FROM public.patient_timeline_events WHERE id = 'd6000000-0000-4000-8000-000000000005'$s$, 'rows=0');
SELECT pg_temp.run_case('paciente não lê evento legado sem autor', 'd2000000-0000-4000-8000-0000000000b1',
  $s$SELECT 1 FROM public.patient_timeline_events WHERE id = 'd6000000-0000-4000-8000-000000000006'$s$, 'rows=0');
SELECT pg_temp.run_case('paciente não lê evento de outro paciente', 'd2000000-0000-4000-8000-0000000000b1',
  $s$SELECT 1 FROM public.patient_timeline_events WHERE id = 'd6000000-0000-4000-8000-000000000007'$s$, 'rows=0');
SELECT pg_temp.run_case('paciente não lê evento de outra clínica', 'd2000000-0000-4000-8000-0000000000b1',
  $s$SELECT 1 FROM public.patient_timeline_events WHERE id = 'd6000000-0000-4000-8000-000000000008'$s$, 'rows=0');
SELECT pg_temp.run_case('paciente lê o compartilhado', 'd2000000-0000-4000-8000-0000000000b1',
  $s$SELECT 1 FROM public.patient_timeline_events WHERE id = 'd6000000-0000-4000-8000-000000000003'$s$, 'rows=1');
SELECT pg_temp.run_case('RPC do infográfico: só o compartilhado e não sensível', 'd2000000-0000-4000-8000-0000000000b1',
  $s$SELECT * FROM public.get_patient_infographic_timeline('d3000000-0000-4000-8000-000000000001')$s$, 'rows=1');
SELECT pg_temp.run_case('paciente não pede o infográfico de outro paciente', 'd2000000-0000-4000-8000-0000000000b1',
  $s$SELECT * FROM public.get_patient_infographic_timeline('d3000000-0000-4000-8000-000000000002')$s$, 'rows=0');
SELECT pg_temp.run_case('select embutido (eventos + ligações) não vaza evento oculto', 'd2000000-0000-4000-8000-0000000000b1',
  $s$SELECT e.id, (SELECT count(*) FROM public.timeline_event_people t WHERE t.event_id = e.id) FROM public.patient_timeline_events e WHERE e.id IN ('d6000000-0000-4000-8000-000000000002','d6000000-0000-4000-8000-000000000003')$s$, 'rows=1');

-- ===== 2. Leitura: equipe intacta =====
SELECT pg_temp.run_case('psicóloga A lê todos os eventos dos seus pacientes', 'd2000000-0000-4000-8000-0000000000a1',
  $s$SELECT 1 FROM public.patient_timeline_events$s$, 'rows=7');
SELECT pg_temp.run_case('psicóloga B só a própria clínica', 'd2000000-0000-4000-8000-0000000000a2',
  $s$SELECT 1 FROM public.patient_timeline_events$s$, 'rows=1');
SELECT pg_temp.run_case('RPC do infográfico para a equipe: compartilhados', 'd2000000-0000-4000-8000-0000000000a1',
  $s$SELECT * FROM public.get_patient_infographic_timeline('d3000000-0000-4000-8000-000000000001')$s$, 'rows=2');
SELECT pg_temp.run_case('paciente da clínica B não lê nada da clínica A', 'd2000000-0000-4000-8000-0000000000b3',
  $s$SELECT 1 FROM public.patient_timeline_events$s$, 'rows=0');

-- ===== 3. Escrita: paciente =====
SELECT pg_temp.run_case('paciente edita o próprio evento', 'd2000000-0000-4000-8000-0000000000b1',
  $s$UPDATE public.patient_timeline_events SET title = 'x' WHERE id = 'd6000000-0000-4000-8000-000000000001'$s$, 'rows=1');
SELECT pg_temp.run_case('paciente não edita evento da equipe', 'd2000000-0000-4000-8000-0000000000b1',
  $s$UPDATE public.patient_timeline_events SET title = 'x' WHERE id = 'd6000000-0000-4000-8000-000000000002'$s$, 'rows=0');
SELECT pg_temp.run_case('paciente não edita evento da equipe compartilhado', 'd2000000-0000-4000-8000-0000000000b1',
  $s$UPDATE public.patient_timeline_events SET title = 'x' WHERE id = 'd6000000-0000-4000-8000-000000000003'$s$, 'rows=0');
SELECT pg_temp.run_case('paciente não edita evento próprio marcado sensível', 'd2000000-0000-4000-8000-0000000000b1',
  $s$UPDATE public.patient_timeline_events SET title = 'x' WHERE id = 'd6000000-0000-4000-8000-000000000005'$s$, 'rows=0');
SELECT pg_temp.run_case('paciente não edita evento legado sem autor', 'd2000000-0000-4000-8000-0000000000b1',
  $s$UPDATE public.patient_timeline_events SET title = 'x' WHERE id = 'd6000000-0000-4000-8000-000000000006'$s$, 'rows=0');
SELECT pg_temp.run_case('paciente não edita evento de outro paciente', 'd2000000-0000-4000-8000-0000000000b1',
  $s$UPDATE public.patient_timeline_events SET title = 'x' WHERE id = 'd6000000-0000-4000-8000-000000000007'$s$, 'rows=0');
SELECT pg_temp.run_case('paciente não marca o próprio evento como sensível', 'd2000000-0000-4000-8000-0000000000b1',
  $s$UPDATE public.patient_timeline_events SET is_sensitive = true WHERE id = 'd6000000-0000-4000-8000-000000000001'$s$, 'err=42501');
SELECT pg_temp.run_case('paciente não troca a autoria', 'd2000000-0000-4000-8000-0000000000b1',
  $s$UPDATE public.patient_timeline_events SET created_by = 'd2000000-0000-4000-8000-0000000000a1' WHERE id = 'd6000000-0000-4000-8000-000000000001'$s$, 'err=42501');
SELECT pg_temp.run_case('paciente não move o evento para outro paciente', 'd2000000-0000-4000-8000-0000000000b1',
  $s$UPDATE public.patient_timeline_events SET patient_id = 'd3000000-0000-4000-8000-000000000002' WHERE id = 'd6000000-0000-4000-8000-000000000001'$s$, 'err=P0001');
SELECT pg_temp.run_case('paciente não move o evento para outra clínica', 'd2000000-0000-4000-8000-0000000000b1',
  $s$UPDATE public.patient_timeline_events SET clinic_id = 'd1000000-0000-4000-8000-000000000002' WHERE id = 'd6000000-0000-4000-8000-000000000001'$s$, 'err=P0001');
SELECT pg_temp.run_case('paciente não se autoriza a compartilhar (valor volta)', 'd2000000-0000-4000-8000-0000000000b1',
  $s$WITH u AS (UPDATE public.patient_timeline_events SET shared_with_patient = true WHERE id = 'd6000000-0000-4000-8000-000000000001' RETURNING shared_with_patient) SELECT 1 FROM u WHERE NOT shared_with_patient$s$, 'rows=1');
SELECT pg_temp.run_case('paciente cria evento próprio', 'd2000000-0000-4000-8000-0000000000b1',
  $s$INSERT INTO public.patient_timeline_events (clinic_id, patient_id, title) VALUES ('d1000000-0000-4000-8000-000000000001', 'd3000000-0000-4000-8000-000000000001', 'nova')$s$, 'rows=1');
SELECT pg_temp.run_case('paciente cria evento: autoria vira ela mesma', 'd2000000-0000-4000-8000-0000000000b1',
  $s$WITH n AS (INSERT INTO public.patient_timeline_events (clinic_id, patient_id, title, created_by) VALUES ('d1000000-0000-4000-8000-000000000001', 'd3000000-0000-4000-8000-000000000001', 'nova', 'd2000000-0000-4000-8000-0000000000a1') RETURNING created_by) SELECT 1 FROM n WHERE created_by = 'd2000000-0000-4000-8000-0000000000b1'$s$, 'rows=1');
SELECT pg_temp.run_case('paciente não cria evento sensível', 'd2000000-0000-4000-8000-0000000000b1',
  $s$INSERT INTO public.patient_timeline_events (clinic_id, patient_id, title, is_sensitive) VALUES ('d1000000-0000-4000-8000-000000000001', 'd3000000-0000-4000-8000-000000000001', 'nova', true)$s$, 'err=42501');
SELECT pg_temp.run_case('paciente não cria evento para outro paciente', 'd2000000-0000-4000-8000-0000000000b1',
  $s$INSERT INTO public.patient_timeline_events (clinic_id, patient_id, title) VALUES ('d1000000-0000-4000-8000-000000000001', 'd3000000-0000-4000-8000-000000000002', 'nova')$s$, 'err=P0001');

-- ===== 4. Escrita: equipe intacta =====
SELECT pg_temp.run_case('psicóloga edita evento da paciente', 'd2000000-0000-4000-8000-0000000000a1',
  $s$UPDATE public.patient_timeline_events SET title = 'x' WHERE id = 'd6000000-0000-4000-8000-000000000001'$s$, 'rows=1');
SELECT pg_temp.run_case('psicóloga marca evento sensível', 'd2000000-0000-4000-8000-0000000000a1',
  $s$UPDATE public.patient_timeline_events SET is_sensitive = true WHERE id = 'd6000000-0000-4000-8000-000000000001'$s$, 'rows=1');
SELECT pg_temp.run_case('psicóloga compartilha evento', 'd2000000-0000-4000-8000-0000000000a1',
  $s$UPDATE public.patient_timeline_events SET shared_with_patient = true WHERE id = 'd6000000-0000-4000-8000-000000000002'$s$, 'rows=1');
SELECT pg_temp.run_case('psicóloga cria evento sensível', 'd2000000-0000-4000-8000-0000000000a1',
  $s$INSERT INTO public.patient_timeline_events (clinic_id, patient_id, created_by, title, is_sensitive) VALUES ('d1000000-0000-4000-8000-000000000001', 'd3000000-0000-4000-8000-000000000001', 'd2000000-0000-4000-8000-0000000000a1', 'n', true)$s$, 'rows=1');
SELECT pg_temp.run_case('psicóloga B não edita evento da clínica A', 'd2000000-0000-4000-8000-0000000000a2',
  $s$UPDATE public.patient_timeline_events SET title = 'x' WHERE id = 'd6000000-0000-4000-8000-000000000001'$s$, 'rows=0');

-- ===== 5. Ligações evento-pessoa =====
SELECT pg_temp.run_case('paciente lê ligações de evento e pessoa visíveis', 'd2000000-0000-4000-8000-0000000000b1',
  $s$SELECT 1 FROM public.timeline_event_people$s$, 'rows=2');
SELECT pg_temp.run_case('paciente não lê ligação de evento oculto', 'd2000000-0000-4000-8000-0000000000b1',
  $s$SELECT 1 FROM public.timeline_event_people WHERE id = 'd7000000-0000-4000-8000-000000000002'$s$, 'rows=0');
SELECT pg_temp.run_case('paciente não lê ligação com pessoa sensível', 'd2000000-0000-4000-8000-0000000000b1',
  $s$SELECT 1 FROM public.timeline_event_people WHERE id = 'd7000000-0000-4000-8000-000000000004'$s$, 'rows=0');
SELECT pg_temp.run_case('paciente liga o próprio evento a pessoa visível', 'd2000000-0000-4000-8000-0000000000b1',
  $s$INSERT INTO public.timeline_event_people (clinic_id, patient_id, event_id, person_id) VALUES ('d1000000-0000-4000-8000-000000000001', 'd3000000-0000-4000-8000-000000000001', 'd6000000-0000-4000-8000-000000000001', 'd4000000-0000-4000-8000-000000000001')$s$, 'rows=1');
SELECT pg_temp.run_case('paciente NÃO liga pessoa sensível', 'd2000000-0000-4000-8000-0000000000b1',
  $s$INSERT INTO public.timeline_event_people (clinic_id, patient_id, event_id, person_id) VALUES ('d1000000-0000-4000-8000-000000000001', 'd3000000-0000-4000-8000-000000000001', 'd6000000-0000-4000-8000-000000000001', 'd4000000-0000-4000-8000-000000000002')$s$, 'err=P0001');
SELECT pg_temp.run_case('paciente NÃO liga a evento invisível', 'd2000000-0000-4000-8000-0000000000b1',
  $s$INSERT INTO public.timeline_event_people (clinic_id, patient_id, event_id, person_id) VALUES ('d1000000-0000-4000-8000-000000000001', 'd3000000-0000-4000-8000-000000000001', 'd6000000-0000-4000-8000-000000000002', 'd4000000-0000-4000-8000-000000000003')$s$, 'err=P0001');
SELECT pg_temp.run_case('paciente NÃO liga a evento sensível', 'd2000000-0000-4000-8000-0000000000b1',
  $s$INSERT INTO public.timeline_event_people (clinic_id, patient_id, event_id, person_id) VALUES ('d1000000-0000-4000-8000-000000000001', 'd3000000-0000-4000-8000-000000000001', 'd6000000-0000-4000-8000-000000000004', 'd4000000-0000-4000-8000-000000000003')$s$, 'err=P0001');
SELECT pg_temp.run_case('paciente remove a própria ligação', 'd2000000-0000-4000-8000-0000000000b1',
  $s$DELETE FROM public.timeline_event_people WHERE id = 'd7000000-0000-4000-8000-000000000003'$s$, 'rows=1');
SELECT pg_temp.run_case('paciente não remove ligação da equipe', 'd2000000-0000-4000-8000-0000000000b1',
  $s$DELETE FROM public.timeline_event_people WHERE id = 'd7000000-0000-4000-8000-000000000001'$s$, 'rows=0');
SELECT pg_temp.run_case('paciente não remove ligação de evento oculto', 'd2000000-0000-4000-8000-0000000000b1',
  $s$DELETE FROM public.timeline_event_people WHERE id = 'd7000000-0000-4000-8000-000000000002'$s$, 'rows=0');
SELECT pg_temp.run_case('psicóloga lê todas as ligações', 'd2000000-0000-4000-8000-0000000000a1',
  $s$SELECT 1 FROM public.timeline_event_people$s$, 'rows=4');
SELECT pg_temp.run_case('psicóloga liga evento e pessoa sensível', 'd2000000-0000-4000-8000-0000000000a1',
  $s$INSERT INTO public.timeline_event_people (clinic_id, patient_id, event_id, person_id, created_by) VALUES ('d1000000-0000-4000-8000-000000000001', 'd3000000-0000-4000-8000-000000000001', 'd6000000-0000-4000-8000-000000000002', 'd4000000-0000-4000-8000-000000000002', 'd2000000-0000-4000-8000-0000000000a1')$s$, 'rows=1');
SELECT pg_temp.run_case('psicóloga remove qualquer ligação', 'd2000000-0000-4000-8000-0000000000a1',
  $s$DELETE FROM public.timeline_event_people WHERE id = 'd7000000-0000-4000-8000-000000000002'$s$, 'rows=1');

-- ===== 6. Catálogo =====
DO $$
BEGIN
  IF has_function_privilege('anon', 'public.guard_timeline_events_patient_writes()', 'EXECUTE')
     OR has_function_privilege('authenticated', 'public.guard_timeline_events_patient_writes()', 'EXECUTE') THEN
    RAISE EXCEPTION 'FALHA: gatilho guard_timeline_events_patient_writes exposto';
  END IF;
  IF (SELECT count(*) FROM pg_trigger WHERE tgname = 'trg_timeline_events_guard_writes' AND NOT tgisinternal) <> 1 THEN
    RAISE EXCEPTION 'FALHA: gatilho de guarda ausente';
  END IF;
  IF (SELECT count(*) FROM pg_policy WHERE polrelid = 'public.patient_timeline_events'::regclass AND polcmd = 'd') <> 0 THEN
    RAISE EXCEPTION 'FALHA: apareceu policy de DELETE em patient_timeline_events';
  END IF;
  UPDATE _gs SET passed = passed + 3;
END $$;

SELECT 'OK: ' || passed || ' verificações da linha do tempo' AS resultado FROM _gs;
ROLLBACK;
