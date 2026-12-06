-- =============================================================================
-- M3 — Linha do tempo: a paciente só vê/edita o que criou ou o que a equipe compartilhou.
-- Marco: docs/MARCO_LINHA_TEMPO_RLS.md (faixa Crítica). Independe da M1/M2 do genograma,
-- mas a regra "pessoa sensível some" de timeline_event_people vem da M1.
--
-- Antes: patient_timeline_events_select/update só checavam clínica + vínculo; a paciente lia e
-- alterava TODOS os eventos dela pela API, inclusive os da equipe, não compartilhados e sensíveis.
-- Regras novas (papel patient; equipe inalterada):
--   SELECT: NOT is_sensitive AND (created_by = auth.uid() OR shared_with_patient)
--   INSERT: NOT is_sensitive (e created_by sempre = auth.uid(), pelo gatilho)
--   UPDATE: created_by = auth.uid() AND NOT is_sensitive; sem mudar is_sensitive/created_by/
--           patient_id/clinic_id (gatilho; shared_with_patient segue pelo gatilho existente)
--   timeline_event_people: SELECT exige evento visível; INSERT da paciente exige evento E pessoa
--   visíveis (não sensíveis), sem depender do gatilho de consistência.
-- Impacto: eventos da equipe somem de "Minha história" até serem compartilhados; evento com
-- created_by NULL fica oculto para a paciente (produção: 0). Idempotente.
--
-- ROLLBACK (só com B): recria as policies originais e remove o gatilho.
-- ROLLBACK-BEGIN
--   BEGIN;
--   DROP TRIGGER IF EXISTS trg_timeline_events_guard_writes ON public.patient_timeline_events;
--   DROP FUNCTION IF EXISTS public.guard_timeline_events_patient_writes();
--   DROP POLICY IF EXISTS patient_timeline_events_select ON public.patient_timeline_events;
--   CREATE POLICY patient_timeline_events_select ON public.patient_timeline_events FOR SELECT TO authenticated
--     USING (clinic_id = public.current_clinic_id() AND public.user_can_access_patient(patient_id));
--   DROP POLICY IF EXISTS patient_timeline_events_insert ON public.patient_timeline_events;
--   CREATE POLICY patient_timeline_events_insert ON public.patient_timeline_events FOR INSERT TO authenticated
--     WITH CHECK (clinic_id = public.current_clinic_id() AND (
--       (public.current_role() = 'patient' AND patient_id = public.current_patient_id()
--         AND (created_by IS NULL OR created_by = auth.uid()))
--       OR (public.is_staff() AND public.user_can_access_patient(patient_id))));
--   DROP POLICY IF EXISTS patient_timeline_events_update ON public.patient_timeline_events;
--   CREATE POLICY patient_timeline_events_update ON public.patient_timeline_events FOR UPDATE TO authenticated
--     USING (clinic_id = public.current_clinic_id() AND public.user_can_access_patient(patient_id))
--     WITH CHECK (clinic_id = public.current_clinic_id() AND public.user_can_access_patient(patient_id));
--   DROP POLICY IF EXISTS timeline_event_people_select ON public.timeline_event_people;
--   CREATE POLICY timeline_event_people_select ON public.timeline_event_people FOR SELECT TO authenticated
--     USING (clinic_id = public.current_clinic_id() AND public.user_can_access_patient(patient_id)
--            AND EXISTS (SELECT 1 FROM public.genogram_people p WHERE p.id = person_id));
--   DROP POLICY IF EXISTS timeline_event_people_insert ON public.timeline_event_people;
--   CREATE POLICY timeline_event_people_insert ON public.timeline_event_people FOR INSERT TO authenticated
--     WITH CHECK (clinic_id = public.current_clinic_id() AND (
--       (public.current_role() = 'patient' AND patient_id = public.current_patient_id()
--         AND (created_by IS NULL OR created_by = auth.uid()))
--       OR (public.is_staff() AND public.user_can_access_patient(patient_id))));
--   COMMIT;
-- ROLLBACK-END
-- =============================================================================

BEGIN;

-- ---------------------------------------------------------------------------
-- patient_timeline_events
-- ---------------------------------------------------------------------------
DROP POLICY IF EXISTS patient_timeline_events_select ON public.patient_timeline_events;
CREATE POLICY patient_timeline_events_select
  ON public.patient_timeline_events
  FOR SELECT
  TO authenticated
  USING (
    clinic_id = public.current_clinic_id()
    AND public.user_can_access_patient(patient_id)
    AND (
      public.current_role() IS DISTINCT FROM 'patient'
      OR (NOT is_sensitive AND (created_by = auth.uid() OR shared_with_patient))
    )
  );

DROP POLICY IF EXISTS patient_timeline_events_insert ON public.patient_timeline_events;
CREATE POLICY patient_timeline_events_insert
  ON public.patient_timeline_events
  FOR INSERT
  TO authenticated
  WITH CHECK (
    clinic_id = public.current_clinic_id()
    AND (
      (
        public.current_role() = 'patient'
        AND patient_id = public.current_patient_id()
        AND (created_by IS NULL OR created_by = auth.uid())
        AND NOT is_sensitive
      )
      OR (
        public.is_staff()
        AND public.user_can_access_patient(patient_id)
      )
    )
  );

DROP POLICY IF EXISTS patient_timeline_events_update ON public.patient_timeline_events;
CREATE POLICY patient_timeline_events_update
  ON public.patient_timeline_events
  FOR UPDATE
  TO authenticated
  USING (
    clinic_id = public.current_clinic_id()
    AND public.user_can_access_patient(patient_id)
    AND (public.current_role() IS DISTINCT FROM 'patient'
         OR (created_by = auth.uid() AND NOT is_sensitive))
  )
  WITH CHECK (
    clinic_id = public.current_clinic_id()
    AND public.user_can_access_patient(patient_id)
    AND (public.current_role() IS DISTINCT FROM 'patient'
         OR (created_by = auth.uid() AND NOT is_sensitive))
  );

-- Trava de colunas para a paciente (equipe e service_role passam sem alteração).
-- shared_with_patient continua a cargo de guard_timeline_shared_with_patient.
CREATE OR REPLACE FUNCTION public.guard_timeline_events_patient_writes()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = public
AS $$
BEGIN
  IF current_user IN ('authenticated', 'anon') AND public.current_role() = 'patient' THEN
    IF TG_OP = 'INSERT' THEN
      IF NEW.is_sensitive THEN
        RAISE EXCEPTION 'Conteúdo sensível é marcado só pela equipe' USING ERRCODE = '42501';
      END IF;
      NEW.created_by := auth.uid();
    ELSE
      IF NEW.is_sensitive IS DISTINCT FROM OLD.is_sensitive THEN
        RAISE EXCEPTION 'Conteúdo sensível é marcado só pela equipe' USING ERRCODE = '42501';
      END IF;
      IF NEW.created_by IS DISTINCT FROM OLD.created_by THEN
        RAISE EXCEPTION 'Autoria do registro não pode ser alterada' USING ERRCODE = '42501';
      END IF;
      IF NEW.patient_id IS DISTINCT FROM OLD.patient_id
         OR NEW.clinic_id IS DISTINCT FROM OLD.clinic_id THEN
        RAISE EXCEPTION 'Paciente e clínica do registro não podem ser alterados' USING ERRCODE = '42501';
      END IF;
    END IF;
  END IF;
  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION public.guard_timeline_events_patient_writes() FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS trg_timeline_events_guard_writes ON public.patient_timeline_events;
CREATE TRIGGER trg_timeline_events_guard_writes
  BEFORE INSERT OR UPDATE ON public.patient_timeline_events
  FOR EACH ROW
  EXECUTE FUNCTION public.guard_timeline_events_patient_writes();

-- ---------------------------------------------------------------------------
-- timeline_event_people: o EXISTS passa pela RLS (evento e pessoa) de quem consulta.
-- ---------------------------------------------------------------------------
DROP POLICY IF EXISTS timeline_event_people_select ON public.timeline_event_people;
CREATE POLICY timeline_event_people_select
  ON public.timeline_event_people
  FOR SELECT
  TO authenticated
  USING (
    clinic_id = public.current_clinic_id()
    AND public.user_can_access_patient(patient_id)
    AND EXISTS (SELECT 1 FROM public.genogram_people p WHERE p.id = person_id)
    AND EXISTS (SELECT 1 FROM public.patient_timeline_events e WHERE e.id = event_id)
  );

DROP POLICY IF EXISTS timeline_event_people_insert ON public.timeline_event_people;
CREATE POLICY timeline_event_people_insert
  ON public.timeline_event_people
  FOR INSERT
  TO authenticated
  WITH CHECK (
    clinic_id = public.current_clinic_id()
    AND (
      (
        public.current_role() = 'patient'
        AND patient_id = public.current_patient_id()
        AND (created_by IS NULL OR created_by = auth.uid())
        AND EXISTS (SELECT 1 FROM public.patient_timeline_events e WHERE e.id = event_id)
        AND EXISTS (SELECT 1 FROM public.genogram_people p WHERE p.id = person_id)
      )
      OR (
        public.is_staff()
        AND public.user_can_access_patient(patient_id)
      )
    )
  );

COMMIT;
