-- =============================================================================
-- M2 de 2 — Genograma: observações (notes) só pela função get_genogram_notes.
-- Marco: docs/MARCO_GENOGRAMA_SENSIVEL.md. Depende da M1 (20261206120000), que cria
-- get_genogram_notes.
--
-- APLICAR SÓ DEPOIS de publicar o app que lê notes pela função e não usa
-- select('*') em genogram_people/genogram_relationships: com esta migration, qualquer
-- leitura direta de `notes` ou de `*` nessas tabelas falha ("permission denied").
-- Escrita de notes (INSERT/UPDATE) não muda. Coluna NOVA nessas tabelas precisa de
-- GRANT SELECT explícito (o teste cobre). Idempotente.
--
-- ROLLBACK (só com B): devolve o SELECT da tabela inteira.
-- ROLLBACK-BEGIN
--   BEGIN;
--   GRANT SELECT ON public.genogram_people TO authenticated, anon;
--   GRANT SELECT ON public.genogram_relationships TO authenticated, anon;
--   COMMIT;
-- ROLLBACK-END
-- =============================================================================

BEGIN;

REVOKE SELECT ON public.genogram_people FROM authenticated, anon;
REVOKE SELECT ON public.genogram_relationships FROM authenticated, anon;

DO $$
DECLARE
  t text;
  cols text;
BEGIN
  FOREACH t IN ARRAY ARRAY['genogram_people', 'genogram_relationships'] LOOP
    SELECT string_agg(format('%I', column_name), ', ' ORDER BY ordinal_position)
      INTO cols
      FROM information_schema.columns
     WHERE table_schema = 'public' AND table_name = t AND column_name <> 'notes';
    EXECUTE format('GRANT SELECT (%s) ON public.%I TO authenticated', cols, t);
  END LOOP;
END $$;

COMMIT;
