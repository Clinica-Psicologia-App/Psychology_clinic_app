-- =============================================================================
-- Aceite dos Termos e da Política no acesso direto (LGPD).
-- MARCO_ACEITE_TERMOS_ACESSO_DIRETO, item 1 (servidor).
--
--  1. current_legal_versions: versões vigentes, fixas no servidor.
--  2. accept_current_legal_documents: o próprio usuário logado registra o aceite
--     (terms e privacy). Titular, clínica, horário e origem vêm do servidor; o
--     cliente informa as versões, e só as vigentes são aceitas. Repetir a
--     chamada não duplica nem altera.
--  3. has_accepted_legal_documents: diz se o próprio usuário já aceitou as duas
--     versões informadas (de qualquer origem, inclusive o convite).
--  4. legal_consents: anon e PUBLIC sem privilégio; authenticated só com SELECT;
--     sai a policy legal_consents_insert_own. A policy de leitura não muda. O
--     convite grava com service_role e não muda.
--
-- ORDEM NA PRODUÇÃO: aplicar ANTES de distribuir o app que mostra a tela de
-- aceite. Sem estas funções, esse app fica preso na tela.
--
-- VERSÃO NOVA dos Termos ou da Política: migration que atualiza
-- current_legal_versions() com os mesmos valores de
-- mobile/lib/core/legal/legal_documents.dart, aplicada antes do APK novo. A
-- partir dela, quem usa APK antigo e ainda não aceitou não consegue aceitar.
--
-- Rollback comentado no fim do arquivo.
-- =============================================================================

BEGIN;

-- 1) Versões vigentes (iguais a LegalDocuments no app).
CREATE OR REPLACE FUNCTION public.current_legal_versions(
  OUT terms text,
  OUT privacy text
)
LANGUAGE sql
IMMUTABLE
SET search_path = public, pg_temp
AS $$
  SELECT '2026-06-15'::text, '2026-06-15'::text;
$$;

COMMENT ON FUNCTION public.current_legal_versions() IS
  'Versões vigentes dos Termos e da Política. Uso interno do servidor.';

-- 2) Registrar o aceite do próprio usuário.
CREATE OR REPLACE FUNCTION public.accept_current_legal_documents(
  p_terms_version text,
  p_privacy_version text
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_profile_id uuid := auth.uid();
  v_clinic_id  uuid;
  v_terms      text := btrim(p_terms_version, E' \t\r\n');
  v_privacy    text := btrim(p_privacy_version, E' \t\r\n');
BEGIN
  -- Recusa vazia, nula, antiga, futura ou inventada.
  IF NOT EXISTS (
    SELECT 1 FROM public.current_legal_versions() v
    WHERE v.terms = v_terms AND v.privacy = v_privacy
  ) THEN
    RAISE EXCEPTION 'As versões informadas dos Termos e da Política não são as vigentes.'
      USING ERRCODE = '22023';
  END IF;

  -- Sem sessão, sem perfil ou perfil inativo: nada é gravado.
  SELECT p.clinic_id INTO v_clinic_id
  FROM public.profiles p
  WHERE p.id = v_profile_id AND p.is_active;

  IF v_clinic_id IS NULL THEN
    RAISE EXCEPTION 'Perfil ativo não encontrado para registrar o aceite.'
      USING ERRCODE = '42501';
  END IF;

  INSERT INTO public.legal_consents
    (clinic_id, profile_id, document_type, document_version, accepted_at, source)
  VALUES
    (v_clinic_id, v_profile_id, 'terms',   v_terms,   now(), 'first-login'),
    (v_clinic_id, v_profile_id, 'privacy', v_privacy, now(), 'first-login')
  ON CONFLICT ON CONSTRAINT legal_consents_unique DO NOTHING;
END;
$$;

COMMENT ON FUNCTION public.accept_current_legal_documents(text, text) IS
  'Aceite dos Termos e da Política pelo próprio usuário (auth.uid()), com horário do servidor. Idempotente.';

-- 3) Consultar o aceite do próprio usuário.
CREATE OR REPLACE FUNCTION public.has_accepted_legal_documents(
  p_terms_version text,
  p_privacy_version text
)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
  SELECT
    EXISTS (
      SELECT 1 FROM public.legal_consents c
      WHERE c.profile_id = auth.uid()
        AND c.document_type = 'terms'
        AND c.document_version = NULLIF(btrim(p_terms_version, E' \t\r\n'), '')
    )
    AND EXISTS (
      SELECT 1 FROM public.legal_consents c
      WHERE c.profile_id = auth.uid()
        AND c.document_type = 'privacy'
        AND c.document_version = NULLIF(btrim(p_privacy_version, E' \t\r\n'), '')
    );
$$;

COMMENT ON FUNCTION public.has_accepted_legal_documents(text, text) IS
  'Verdadeiro se o próprio usuário (auth.uid()) já aceitou as duas versões informadas.';

REVOKE ALL ON FUNCTION public.current_legal_versions()
  FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.accept_current_legal_documents(text, text)
  FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.has_accepted_legal_documents(text, text)
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.accept_current_legal_documents(text, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.has_accepted_legal_documents(text, text) TO authenticated;

-- 4) O cliente só lê. TRUNCATE, TRIGGER e REFERENCES não passam pela RLS.
--    (REVOKE ALL na tabela retira também os privilégios de coluna.)
REVOKE ALL ON TABLE public.legal_consents FROM PUBLIC, anon, authenticated;
GRANT SELECT ON TABLE public.legal_consents TO authenticated;
DROP POLICY IF EXISTS legal_consents_insert_own ON public.legal_consents;

-- 5) Conferência: aborta tudo se o estado final não for o esperado.
DO $check$
DECLARE
  v_table constant regclass := 'public.legal_consents'::regclass;
  v_priv text;
  v_fn text;
BEGIN
  FOREACH v_priv IN ARRAY ARRAY['INSERT','UPDATE','DELETE','TRUNCATE','REFERENCES','TRIGGER'] LOOP
    IF has_table_privilege('anon', v_table, v_priv)
      OR has_table_privilege('authenticated', v_table, v_priv) THEN
      RAISE EXCEPTION 'anon/authenticated ainda tem % em legal_consents', v_priv;
    END IF;
  END LOOP;
  IF has_table_privilege('anon', v_table, 'SELECT')
    OR has_any_column_privilege('anon', v_table, 'SELECT, INSERT, UPDATE, REFERENCES')
    OR has_any_column_privilege('authenticated', v_table, 'INSERT, UPDATE, REFERENCES') THEN
    RAISE EXCEPTION 'privilégio de leitura/coluna não esperado em legal_consents';
  END IF;
  IF EXISTS (SELECT 1 FROM pg_catalog.pg_policies
             WHERE schemaname = 'public' AND tablename = 'legal_consents'
               AND cmd <> 'SELECT') THEN
    RAISE EXCEPTION 'legal_consents ainda tem policy de escrita';
  END IF;
  IF NOT has_table_privilege('authenticated', v_table, 'SELECT')
    OR NOT has_table_privilege('service_role', v_table, 'SELECT')
    OR NOT has_table_privilege('service_role', v_table, 'INSERT') THEN
    RAISE EXCEPTION 'privilégio necessário ausente em legal_consents';
  END IF;
  IF NOT (SELECT relrowsecurity FROM pg_catalog.pg_class WHERE oid = v_table) THEN
    RAISE EXCEPTION 'RLS desligada em legal_consents';
  END IF;
  FOREACH v_fn IN ARRAY ARRAY[
    'public.accept_current_legal_documents(text, text)',
    'public.has_accepted_legal_documents(text, text)'
  ] LOOP
    IF NOT has_function_privilege('authenticated', v_fn, 'EXECUTE')
      OR has_function_privilege('anon', v_fn, 'EXECUTE')
      OR has_function_privilege('service_role', v_fn, 'EXECUTE') THEN
      RAISE EXCEPTION 'EXECUTE inesperado em %', v_fn;
    END IF;
  END LOOP;
  IF has_function_privilege('anon', 'public.current_legal_versions()', 'EXECUTE')
    OR has_function_privilege('authenticated', 'public.current_legal_versions()', 'EXECUTE')
    OR has_function_privilege('service_role', 'public.current_legal_versions()', 'EXECUTE') THEN
    RAISE EXCEPTION 'EXECUTE inesperado em current_legal_versions';
  END IF;
END
$check$;

COMMIT;

-- =============================================================================
-- ROLLBACK (volta ao comportamento anterior). Os aceites já gravados ficam: são
-- prova de consentimento e não se apagam. Reverter só depois de retirar do uso o
-- app que chama estas funções.
--
-- Devolve o que o fluxo anterior usava (INSERT e SELECT para authenticated). Não
-- devolve de propósito UPDATE, DELETE, TRUNCATE, TRIGGER, REFERENCES nem o acesso
-- de anon, que nenhum fluxo usa. No banco local o estado anterior era GRANT ALL
-- para anon e authenticated; na produção, conferir a leitura feita antes de
-- aplicar.
--
-- BEGIN;
-- DROP FUNCTION IF EXISTS public.accept_current_legal_documents(text, text);
-- DROP FUNCTION IF EXISTS public.has_accepted_legal_documents(text, text);
-- DROP FUNCTION IF EXISTS public.current_legal_versions();
-- GRANT INSERT ON TABLE public.legal_consents TO authenticated;
-- CREATE POLICY legal_consents_insert_own
--   ON public.legal_consents
--   FOR INSERT
--   TO authenticated
--   WITH CHECK (
--     profile_id = auth.uid()
--     AND clinic_id = public.current_clinic_id()
--   );
-- COMMIT;
-- =============================================================================
