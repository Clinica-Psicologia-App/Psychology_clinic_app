-- =============================================================================
-- M1 de 2. Genograma: "sensível" é só da equipe (faixa Crítica; decisão do Bruno, 06/12/2026).
-- Marco: docs/MARCO_GENOGRAMA_SENSIVEL.md. Parecer: VIUVA-NEGRA_GENOGRAMA_SENSIVEL.md.
--
--  1. Paciente não lê pessoa nem relação com is_sensitive = true. A relação também
--     some se uma das duas pessoas for sensível; a ligação pessoa ↔ acontecimento
--     (timeline_event_people) some junto com a pessoa sensível.
--  2. Paciente não grava is_sensitive = true nem muda is_sensitive.
--  3. Paciente só altera e exclui (logicamente) o que ela mesma criou (created_by =
--     auth.uid()); linhas da equipe ficam só leitura para ela.
--  4. A equipe (psicóloga com acesso) segue lendo e editando tudo da clínica.
--  5. Exceção: a paciente sempre edita a própria pessoa 'self' ('Paciente' é o valor que o app do genograma grava) (gênero, ano etc.),
--     sem excluí-la, marcá-la como sensível ou trocar o vínculo 'self'.
--  6. Ligação evento-pessoa: a paciente só apaga a que ela criou.
--  7. notes: a paciente só lê notes que ELA escreveu (autoria da nota, coluna notes_written_by,
--     preenchida por trigger; legado NULL = autor desconhecido, falha fechada) via get_genogram_notes (DEFINER), e não
--     altera nota escrita pela equipe. (O REVOKE da coluna fica na M2, 20261206120100.)
--
-- Nada é apagado e nenhuma coluna muda; só policies, uma trigger e a função de
-- exclusão. Idempotente (DROP POLICY IF EXISTS / CREATE OR REPLACE).
--
-- ATENÇÃO (dados antigos): linha do paciente com created_by NULL (exceto 'self') deixa de
-- ser editável por ela (só leitura). A trigger passa a preencher created_by nos novos
-- INSERTs; conferir em produção quantas linhas têm created_by NULL antes do B.
--
-- ROLLBACK (só com B). SQL completo e autocontido: volta às policies de 20250531210021 e
-- 20261103110000, à política de DELETE de 20260820120000 e ao delete_genogram_person de
-- 20261103110000. (O teste supabase/tests/genogram-sensivel-tests.sql extrai estas linhas,
-- executa e reaplica a migration.)
-- ROLLBACK-BEGIN
--   BEGIN;
--   -- se a M2 (20261206120100) estiver aplicada, rode o rollback dela ANTES deste.
--   DROP FUNCTION IF EXISTS public.get_genogram_notes(uuid);
--   DROP TRIGGER IF EXISTS trg_genogram_people_notes_author ON public.genogram_people;
--   DROP TRIGGER IF EXISTS trg_genogram_relationships_notes_author ON public.genogram_relationships;
--   DROP FUNCTION IF EXISTS public.track_genogram_notes_author();
--   ALTER TABLE public.genogram_people DROP COLUMN IF EXISTS notes_written_by;
--   ALTER TABLE public.genogram_relationships DROP COLUMN IF EXISTS notes_written_by;
--   DROP TRIGGER IF EXISTS trg_genogram_people_guard_patient ON public.genogram_people;
--   DROP TRIGGER IF EXISTS trg_genogram_relationships_guard_patient ON public.genogram_relationships;
--   DROP TRIGGER IF EXISTS trg_timeline_event_people_guard_patient ON public.timeline_event_people;
--   DROP FUNCTION IF EXISTS public.guard_genogram_patient_writes();
--   DROP FUNCTION IF EXISTS public.guard_timeline_event_people_patient_insert();
--   DROP POLICY IF EXISTS genogram_people_select ON public.genogram_people;
--   CREATE POLICY genogram_people_select ON public.genogram_people FOR SELECT TO authenticated
--     USING (clinic_id = public.current_clinic_id() AND public.user_can_access_patient(patient_id)
--            AND deleted_at IS NULL);
--   DROP POLICY IF EXISTS genogram_people_insert ON public.genogram_people;
--   CREATE POLICY genogram_people_insert ON public.genogram_people FOR INSERT TO authenticated
--     WITH CHECK (clinic_id = public.current_clinic_id() AND (
--       (public.current_role() = 'patient' AND patient_id = public.current_patient_id()
--         AND (created_by IS NULL OR created_by = auth.uid()))
--       OR (public.is_staff() AND public.user_can_access_patient(patient_id))));
--   DROP POLICY IF EXISTS genogram_people_update ON public.genogram_people;
--   CREATE POLICY genogram_people_update ON public.genogram_people FOR UPDATE TO authenticated
--     USING (clinic_id = public.current_clinic_id() AND public.user_can_access_patient(patient_id))
--     WITH CHECK (clinic_id = public.current_clinic_id() AND public.user_can_access_patient(patient_id));
--   DROP POLICY IF EXISTS genogram_relationships_select ON public.genogram_relationships;
--   CREATE POLICY genogram_relationships_select ON public.genogram_relationships FOR SELECT TO authenticated
--     USING (clinic_id = public.current_clinic_id() AND public.user_can_access_patient(patient_id)
--       AND EXISTS (SELECT 1 FROM public.genogram_people a WHERE a.id = person_a_id)
--       AND EXISTS (SELECT 1 FROM public.genogram_people b WHERE b.id = person_b_id));
--   DROP POLICY IF EXISTS genogram_relationships_insert ON public.genogram_relationships;
--   CREATE POLICY genogram_relationships_insert ON public.genogram_relationships FOR INSERT TO authenticated
--     WITH CHECK (clinic_id = public.current_clinic_id() AND (
--       (public.current_role() = 'patient' AND patient_id = public.current_patient_id()
--         AND (created_by IS NULL OR created_by = auth.uid()))
--       OR (public.is_staff() AND public.user_can_access_patient(patient_id))));
--   DROP POLICY IF EXISTS genogram_relationships_update ON public.genogram_relationships;
--   CREATE POLICY genogram_relationships_update ON public.genogram_relationships FOR UPDATE TO authenticated
--     USING (clinic_id = public.current_clinic_id() AND public.user_can_access_patient(patient_id))
--     WITH CHECK (clinic_id = public.current_clinic_id() AND public.user_can_access_patient(patient_id));
--   DROP POLICY IF EXISTS timeline_event_people_delete ON public.timeline_event_people;
--   CREATE POLICY timeline_event_people_delete ON public.timeline_event_people FOR DELETE TO authenticated
--     USING (clinic_id = public.current_clinic_id() AND public.user_can_access_patient(patient_id));
--   CREATE OR REPLACE FUNCTION public.delete_genogram_person(p_person_id uuid)
--   RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $fn$
--   DECLARE v_person public.genogram_people%ROWTYPE;
--   BEGIN
--     SELECT * INTO v_person FROM public.genogram_people WHERE id = p_person_id AND deleted_at IS NULL;
--     IF NOT FOUND OR v_person.clinic_id IS DISTINCT FROM public.current_clinic_id()
--        OR NOT public.user_can_access_patient(v_person.patient_id) THEN
--       RAISE EXCEPTION 'Pessoa não encontrada' USING ERRCODE = 'P0002';
--     END IF;
--     IF v_person.relationship_to_patient = 'self' THEN
--       RAISE EXCEPTION 'A pessoa do próprio paciente não pode ser excluída' USING ERRCODE = '42501';
--     END IF;
--     UPDATE public.genogram_people SET deleted_at = timezone('utc', now()), deleted_by = auth.uid()
--     WHERE id = p_person_id;
--   END; $fn$;
--   REVOKE ALL ON FUNCTION public.delete_genogram_person(uuid) FROM PUBLIC, anon;
--   GRANT EXECUTE ON FUNCTION public.delete_genogram_person(uuid) TO authenticated;
--   COMMIT;
-- ROLLBACK-END
-- =============================================================================

BEGIN;

-- ---------------------------------------------------------------------------
-- Pessoas
-- ---------------------------------------------------------------------------
DROP POLICY IF EXISTS genogram_people_select ON public.genogram_people;
CREATE POLICY genogram_people_select
  ON public.genogram_people
  FOR SELECT
  TO authenticated
  USING (
    clinic_id = public.current_clinic_id()
    AND public.user_can_access_patient(patient_id)
    AND deleted_at IS NULL
    AND (public.current_role() IS DISTINCT FROM 'patient' OR NOT is_sensitive)
  );

DROP POLICY IF EXISTS genogram_people_insert ON public.genogram_people;
CREATE POLICY genogram_people_insert
  ON public.genogram_people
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

DROP POLICY IF EXISTS genogram_people_update ON public.genogram_people;
CREATE POLICY genogram_people_update
  ON public.genogram_people
  FOR UPDATE
  TO authenticated
  USING (
    clinic_id = public.current_clinic_id()
    AND public.user_can_access_patient(patient_id)
    AND (public.current_role() IS DISTINCT FROM 'patient'
         OR created_by = auth.uid()
         OR relationship_to_patient IN ('self', 'Paciente'))
  )
  WITH CHECK (
    clinic_id = public.current_clinic_id()
    AND public.user_can_access_patient(patient_id)
    AND (public.current_role() IS DISTINCT FROM 'patient'
         OR ((created_by = auth.uid() OR relationship_to_patient IN ('self', 'Paciente')) AND NOT is_sensitive))
  );

-- ---------------------------------------------------------------------------
-- Relações (somem se a própria relação ou qualquer das duas pessoas for sensível;
-- a subconsulta em genogram_people já passa pela RLS acima, e o filtro explícito
-- abaixo mantém a regra mesmo se aquela policy mudar).
-- ---------------------------------------------------------------------------
DROP POLICY IF EXISTS genogram_relationships_select ON public.genogram_relationships;
CREATE POLICY genogram_relationships_select
  ON public.genogram_relationships
  FOR SELECT
  TO authenticated
  USING (
    clinic_id = public.current_clinic_id()
    AND public.user_can_access_patient(patient_id)
    AND (public.current_role() IS DISTINCT FROM 'patient' OR NOT is_sensitive)
    AND EXISTS (
      SELECT 1 FROM public.genogram_people a
      WHERE a.id = person_a_id
        AND (public.current_role() IS DISTINCT FROM 'patient' OR NOT a.is_sensitive)
    )
    AND EXISTS (
      SELECT 1 FROM public.genogram_people b
      WHERE b.id = person_b_id
        AND (public.current_role() IS DISTINCT FROM 'patient' OR NOT b.is_sensitive)
    )
  );

DROP POLICY IF EXISTS genogram_relationships_insert ON public.genogram_relationships;
CREATE POLICY genogram_relationships_insert
  ON public.genogram_relationships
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

DROP POLICY IF EXISTS genogram_relationships_update ON public.genogram_relationships;
CREATE POLICY genogram_relationships_update
  ON public.genogram_relationships
  FOR UPDATE
  TO authenticated
  USING (
    clinic_id = public.current_clinic_id()
    AND public.user_can_access_patient(patient_id)
    AND (public.current_role() IS DISTINCT FROM 'patient' OR created_by = auth.uid())
  )
  WITH CHECK (
    clinic_id = public.current_clinic_id()
    AND public.user_can_access_patient(patient_id)
    AND (public.current_role() IS DISTINCT FROM 'patient'
         OR (created_by = auth.uid() AND NOT is_sensitive))
  );

-- timeline_event_people_select (20261103110000) não muda: o EXISTS em
-- genogram_people passa pela RLS acima, então a ligação com pessoa sensível some
-- para a paciente. O teste SQL cobre esse caso.

-- ---------------------------------------------------------------------------
-- Trava de colunas para a paciente: não muda is_sensitive nem created_by e, ao
-- criar, fica sempre como autora (sem isso uma linha com created_by NULL nasceria
-- travada para ela). Equipe e service_role passam sem alteração.
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.guard_genogram_patient_writes()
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
      IF TG_TABLE_NAME = 'genogram_people'
         AND (to_jsonb(OLD) ->> 'relationship_to_patient') IN ('self', 'Paciente')
         AND ((to_jsonb(NEW) ->> 'relationship_to_patient') IS NULL
              OR (to_jsonb(NEW) ->> 'relationship_to_patient') NOT IN ('self', 'Paciente')) THEN
        RAISE EXCEPTION 'O vínculo da própria pessoa não pode ser alterado' USING ERRCODE = '42501';
      END IF;
    END IF;
  END IF;
  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION public.guard_genogram_patient_writes() FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS trg_genogram_people_guard_patient ON public.genogram_people;
CREATE TRIGGER trg_genogram_people_guard_patient
  BEFORE INSERT OR UPDATE ON public.genogram_people
  FOR EACH ROW
  EXECUTE FUNCTION public.guard_genogram_patient_writes();

DROP TRIGGER IF EXISTS trg_genogram_relationships_guard_patient ON public.genogram_relationships;
CREATE TRIGGER trg_genogram_relationships_guard_patient
  BEFORE INSERT OR UPDATE ON public.genogram_relationships
  FOR EACH ROW
  EXECUTE FUNCTION public.guard_genogram_patient_writes();

-- ---------------------------------------------------------------------------
-- Ligação evento-pessoa: a paciente só apaga a que ela criou (a equipe apaga
-- qualquer uma do paciente). Novas ligações da paciente sempre nascem com autoria.
-- ---------------------------------------------------------------------------
DROP POLICY IF EXISTS timeline_event_people_delete ON public.timeline_event_people;
CREATE POLICY timeline_event_people_delete
  ON public.timeline_event_people
  FOR DELETE
  TO authenticated
  USING (
    clinic_id = public.current_clinic_id()
    AND public.user_can_access_patient(patient_id)
    AND (public.current_role() IS DISTINCT FROM 'patient' OR created_by = auth.uid())
  );

CREATE OR REPLACE FUNCTION public.guard_timeline_event_people_patient_insert()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = public
AS $$
BEGIN
  IF current_user IN ('authenticated', 'anon') AND public.current_role() = 'patient' THEN
    NEW.created_by := auth.uid();
  END IF;
  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION public.guard_timeline_event_people_patient_insert() FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS trg_timeline_event_people_guard_patient ON public.timeline_event_people;
CREATE TRIGGER trg_timeline_event_people_guard_patient
  BEFORE INSERT ON public.timeline_event_people
  FOR EACH ROW
  EXECUTE FUNCTION public.guard_timeline_event_people_patient_insert();

-- ---------------------------------------------------------------------------
-- Observações (notes): autoria da NOTA (não da linha). notes_written_by guarda quem
-- escreveu/alterou a observação pela última vez (trigger; o cliente não grava a
-- coluna). Legado: NULL = autor DESCONHECIDO (falha fechada, decisão do Bruno): a
-- paciente não lê nem altera; a equipe vê tudo. A paciente só lê notes que ela
-- escreveu e não altera nota escrita pela equipe; leitura pela função abaixo.
-- O REVOKE de SELECT na coluna `notes` fica na migration seguinte
-- (20261206120100_genogram_notes_so_funcao.sql), a aplicar só quando o app novo
-- estiver publicado. Esta migration é compatível com o app antigo.
-- ---------------------------------------------------------------------------
ALTER TABLE public.genogram_people
  ADD COLUMN IF NOT EXISTS notes_written_by uuid REFERENCES public.profiles (id) ON DELETE SET NULL;
ALTER TABLE public.genogram_relationships
  ADD COLUMN IF NOT EXISTS notes_written_by uuid REFERENCES public.profiles (id) ON DELETE SET NULL;

COMMENT ON COLUMN public.genogram_people.notes_written_by IS
  'Quem escreveu a observação (notes) por último. NULL = legado/autor desconhecido (a paciente não lê nem altera). Preenchida por trigger.';
COMMENT ON COLUMN public.genogram_relationships.notes_written_by IS
  'Quem escreveu a observação (notes) por último. NULL = legado/autor desconhecido (a paciente não lê nem altera). Preenchida por trigger.';

CREATE OR REPLACE FUNCTION public.track_genogram_notes_author()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = public
AS $$
BEGIN
  IF current_user IN ('authenticated', 'anon') THEN
    IF TG_OP = 'INSERT' THEN
      NEW.notes_written_by := CASE WHEN NULLIF(btrim(NEW.notes), '') IS NOT NULL THEN auth.uid() END;
    ELSIF NEW.notes IS DISTINCT FROM OLD.notes THEN
      IF public.current_role() = 'patient'
         AND NULLIF(btrim(OLD.notes), '') IS NOT NULL
         AND OLD.notes_written_by IS DISTINCT FROM auth.uid() THEN
        RAISE EXCEPTION 'Observação escrita pela equipe não pode ser alterada' USING ERRCODE = '42501';
      END IF;
      NEW.notes_written_by := CASE WHEN NULLIF(btrim(NEW.notes), '') IS NOT NULL THEN auth.uid() END;
    ELSE
      NEW.notes_written_by := OLD.notes_written_by;
    END IF;
  END IF;
  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION public.track_genogram_notes_author() FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS trg_genogram_people_notes_author ON public.genogram_people;
CREATE TRIGGER trg_genogram_people_notes_author
  BEFORE INSERT OR UPDATE ON public.genogram_people
  FOR EACH ROW
  EXECUTE FUNCTION public.track_genogram_notes_author();

DROP TRIGGER IF EXISTS trg_genogram_relationships_notes_author ON public.genogram_relationships;
CREATE TRIGGER trg_genogram_relationships_notes_author
  BEFORE INSERT OR UPDATE ON public.genogram_relationships
  FOR EACH ROW
  EXECUTE FUNCTION public.track_genogram_notes_author();

-- locked = a paciente PODE editar a linha, mas a observação existente é da equipe
-- (texto não é devolvido). Linhas que ela não edita e linhas sensíveis não aparecem.
DROP FUNCTION IF EXISTS public.get_genogram_notes(uuid);
CREATE FUNCTION public.get_genogram_notes(p_patient_id uuid)
RETURNS TABLE (kind text, id uuid, notes text, locked boolean)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_clinic uuid := public.current_clinic_id();
  v_patient boolean := public.current_role() = 'patient';
  v_staff boolean := public.is_staff();
  v_uid uuid := auth.uid();
BEGIN
  IF v_clinic IS NULL
     OR NOT (v_patient OR v_staff)
     OR NOT public.user_can_access_patient(p_patient_id) THEN
    RETURN;
  END IF;

  RETURN QUERY
  SELECT 'person'::text, p.id,
         CASE WHEN v_staff OR p.notes_written_by = v_uid THEN p.notes END,
         v_patient AND p.notes_written_by IS DISTINCT FROM v_uid
  FROM public.genogram_people p
  WHERE p.patient_id = p_patient_id
    AND p.clinic_id = v_clinic
    AND p.deleted_at IS NULL
    AND NULLIF(btrim(p.notes), '') IS NOT NULL
    AND (v_staff OR (NOT p.is_sensitive
                     AND (p.created_by = v_uid OR p.relationship_to_patient IN ('self', 'Paciente'))));

  RETURN QUERY
  SELECT 'relationship'::text, r.id,
         CASE WHEN v_staff OR r.notes_written_by = v_uid THEN r.notes END,
         v_patient AND r.notes_written_by IS DISTINCT FROM v_uid
  FROM public.genogram_relationships r
  WHERE r.patient_id = p_patient_id
    AND r.clinic_id = v_clinic
    AND NULLIF(btrim(r.notes), '') IS NOT NULL
    AND EXISTS (SELECT 1 FROM public.genogram_people a
                WHERE a.id = r.person_a_id AND a.deleted_at IS NULL
                  AND (v_staff OR NOT a.is_sensitive))
    AND EXISTS (SELECT 1 FROM public.genogram_people b
                WHERE b.id = r.person_b_id AND b.deleted_at IS NULL
                  AND (v_staff OR NOT b.is_sensitive))
    AND (v_staff OR (NOT r.is_sensitive AND r.created_by = v_uid));
END;
$$;

REVOKE ALL ON FUNCTION public.get_genogram_notes(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_genogram_notes(uuid) TO authenticated;

-- ---------------------------------------------------------------------------
-- Exclusão lógica: SECURITY DEFINER ignora a RLS, então a regra é repetida aqui.
-- A paciente não enxerga (nem exclui) pessoa sensível e só exclui o que criou.
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.delete_genogram_person(p_person_id uuid)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_person public.genogram_people%ROWTYPE;
  v_is_patient boolean := public.current_role() = 'patient';
BEGIN
  SELECT * INTO v_person
  FROM public.genogram_people
  WHERE id = p_person_id AND deleted_at IS NULL;

  IF NOT FOUND
     OR v_person.clinic_id IS DISTINCT FROM public.current_clinic_id()
     OR NOT public.user_can_access_patient(v_person.patient_id)
     OR (v_is_patient AND v_person.is_sensitive) THEN
    RAISE EXCEPTION 'Pessoa não encontrada' USING ERRCODE = 'P0002';
  END IF;

  IF v_person.relationship_to_patient IN ('self', 'Paciente') THEN
    RAISE EXCEPTION 'A pessoa do próprio paciente não pode ser excluída'
      USING ERRCODE = '42501';
  END IF;

  IF v_is_patient AND v_person.created_by IS DISTINCT FROM auth.uid() THEN
    RAISE EXCEPTION 'Esta pessoa foi cadastrada pela equipe e não pode ser excluída por você'
      USING ERRCODE = '42501';
  END IF;

  UPDATE public.genogram_people
  SET deleted_at = timezone('utc', now()),
      deleted_by = auth.uid()
  WHERE id = p_person_id;
END;
$$;

REVOKE ALL ON FUNCTION public.delete_genogram_person(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.delete_genogram_person(uuid) TO authenticated;

COMMIT;
