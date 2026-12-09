-- =============================================================================
-- PERFIS_RLS (faixa CRÍTICA), ciclo 2: a paciente deixa de ler os perfis da clínica.
-- Marco: esquemacore-fabrica/docs/MARCO_PERFIS_RLS.md (D1 = sim, D2 = fora; itens 1-6 do ciclo 2).
--
-- Antes: profiles_select_clinic_or_self (20250620130032:77) deixava QUALQUER
-- usuário autenticado ler todos os perfis da própria clínica (nome, e-mail,
-- telefone, papel), inclusive a paciente vendo outras pacientes.
--
-- 1. profiles_select_scoped: sem função por linha. auth.uid(), current_role(),
--    current_clinic_id() e patient_visible_profile_ids() entram como (select ...)
--    e são calculados uma vez por consulta (InitPlan):
--      - o próprio perfil; platform_admin todos; psicóloga a própria clínica (como antes);
--      - paciente: os ids de patient_visible_profile_ids();
--      - qualquer outro papel (admin legado, sem perfil): só o próprio.
-- 2. patient_visible_profile_ids(): para a paciente, a psicóloga responsável e quem
--    liberou recurso a ela, este SÓ se for psychologist/platform_admin da clínica da
--    paciente (released_by_profile_id sozinho não basta). Outros papéis: vazio.
-- 3. Gatilho em patient_resource_access (BEFORE INSERT OR UPDATE):
--      - paciente só altera viewed_at e completed_at (únicas colunas que o app grava:
--        therapy_resources_repository markViewed/markCompleted); o resto → 42501;
--      - equipe só grava released_by_profile_id = auth.uid() quando o valor muda
--        (liberar/reativar); revogar (is_active) mantém quem liberou.
--    service_role e manutenção direta (postgres sem SET ROLE) passam.
-- Fora isso nada muda: UPDATE/INSERT de profiles, grants de tabela, demais policies.
-- Testes: supabase/tests/perfis-rls-tests.sql e perfis-rls-roundtrip.sh (banco LOCAL).
--
-- ROLLBACK (só com B): remove o gatilho e as funções novas e recria a policy
-- anterior com o texto exato de 20250620130032:77.
-- ROLLBACK-BEGIN
--   BEGIN;
--   DROP TRIGGER IF EXISTS trg_patient_resource_access_guard_writes ON public.patient_resource_access;
--   DROP FUNCTION IF EXISTS public.guard_patient_resource_access_writes();
--   DROP POLICY IF EXISTS profiles_select_scoped ON public.profiles;
--   DROP POLICY IF EXISTS profiles_select_clinic_or_self ON public.profiles;
--   CREATE POLICY profiles_select_clinic_or_self
--     ON public.profiles
--     FOR SELECT
--     TO authenticated
--     USING (
--       public.current_role()::text = 'platform_admin'
--       OR clinic_id = public.current_clinic_id()
--       OR id = auth.uid()
--     );
--   DROP FUNCTION IF EXISTS public.patient_visible_profile_ids();
--   COMMIT;
-- ROLLBACK-END
-- =============================================================================

BEGIN;

-- ---------------------------------------------------------------------------
-- 2. Perfis que a paciente pode ler além do próprio
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.patient_visible_profile_ids()
RETURNS uuid[]
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT CASE
    WHEN auth.uid() IS NULL OR public.current_role()::text IS DISTINCT FROM 'patient'
      THEN ARRAY[]::uuid[]
    ELSE coalesce((
      SELECT array_agg(DISTINCT v.id)
      FROM (
        SELECT p.responsible_psychologist_id AS id
        FROM public.patients AS p
        WHERE p.profile_id = auth.uid()
          AND p.responsible_psychologist_id IS NOT NULL
        UNION
        SELECT a.released_by_profile_id
        FROM public.patient_resource_access AS a
        JOIN public.patients AS p ON p.id = a.patient_id
        JOIN public.profiles AS staff ON staff.id = a.released_by_profile_id
        WHERE p.profile_id = auth.uid()
          AND staff.role::text IN ('psychologist', 'platform_admin')
          AND staff.clinic_id = p.clinic_id
      ) AS v
    ), ARRAY[]::uuid[])
  END;
$$;

COMMENT ON FUNCTION public.patient_visible_profile_ids() IS
  'RLS de profiles: para a paciente, ids da psicóloga responsável e da equipe da clínica dela que liberou recurso. Outros papéis: vazio.';

-- Sem EXECUTE para PUBLIC/anon. A policy é só TO authenticated, então anon nunca
-- chama a função (papel sem EXECUTE chamando a função derruba o Postgres local).
REVOKE ALL ON FUNCTION public.patient_visible_profile_ids() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.patient_visible_profile_ids() TO authenticated;

-- ---------------------------------------------------------------------------
-- 1. Policy de leitura de profiles
-- ---------------------------------------------------------------------------
DROP POLICY IF EXISTS profiles_select_clinic_or_self ON public.profiles;
DROP POLICY IF EXISTS profiles_select_scoped ON public.profiles;
CREATE POLICY profiles_select_scoped
  ON public.profiles
  FOR SELECT
  TO authenticated
  USING (
    id = (SELECT auth.uid())
    OR (SELECT public.current_role())::text = 'platform_admin'
    OR (
      (SELECT public.current_role())::text = 'psychologist'
      AND clinic_id = (SELECT public.current_clinic_id())
    )
    OR id = ANY ((SELECT public.patient_visible_profile_ids())::uuid[])
  );

-- ---------------------------------------------------------------------------
-- 3. Escrita em patient_resource_access
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.guard_patient_resource_access_writes()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_db_role text := current_setting('role', true);
  v_role text;
BEGIN
  -- Mesmo critério de prevent_profile_privilege_escalation: SET ROLE é imposto pelo
  -- PostgREST; current_user aqui seria o dono da função.
  IF v_db_role = 'service_role'
    OR (v_db_role = 'none' AND session_user IN ('postgres', 'supabase_admin')) THEN
    RETURN NEW;
  END IF;

  v_role := public.current_role()::text;

  IF v_role = 'patient' THEN
    IF TG_OP = 'UPDATE'
      AND (to_jsonb(NEW) - ARRAY['viewed_at', 'completed_at'])
        IS NOT DISTINCT FROM (to_jsonb(OLD) - ARRAY['viewed_at', 'completed_at']) THEN
      RETURN NEW;
    END IF;
    RAISE EXCEPTION USING ERRCODE = '42501',
      MESSAGE = 'Paciente so pode marcar recurso como visto ou concluido';
  END IF;

  IF NEW.released_by_profile_id IS DISTINCT FROM auth.uid()
    AND (TG_OP = 'INSERT' OR NEW.released_by_profile_id IS DISTINCT FROM OLD.released_by_profile_id) THEN
    RAISE EXCEPTION USING ERRCODE = '42501',
      MESSAGE = 'released_by_profile_id deve ser quem libera o recurso';
  END IF;

  RETURN NEW;
END;
$$;

-- Gatilho não exige EXECUTE de quem escreve.
REVOKE ALL ON FUNCTION public.guard_patient_resource_access_writes() FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS trg_patient_resource_access_guard_writes ON public.patient_resource_access;
CREATE TRIGGER trg_patient_resource_access_guard_writes
  BEFORE INSERT OR UPDATE ON public.patient_resource_access
  FOR EACH ROW
  EXECUTE FUNCTION public.guard_patient_resource_access_writes();

COMMIT;
