-- =============================================================================
-- Token de push com um dono só.
-- MARCO_TROCA_DE_CONTA, "Mudança de estratégia" (causa raiz no servidor).
--
-- O token identifica o aparelho. Se uma conta sai e outra entra no mesmo
-- aparelho sem que o token antigo seja invalidado, as duas linhas ficavam na
-- tabela e os avisos da primeira (que podem trazer nome de paciente) chegavam a
-- quem estava usando o aparelho.
--
--  1. Limpeza única: por token, fica só o registro mais recente.
--  2. Trigger: gravar um token tira a linha do mesmo token de outros perfis.
--  3. Índice único por token.
--  4. Coluna push_format (MARCO_PUSH_DESTINATARIO): o formato de push que o app
--     daquele aparelho entende. Nulo = APK antigo, que continua recebendo como
--     antes. O app novo grava 2.
--
-- Ordem em produção: esta migration, depois publicar as funções que usam
-- _shared/push.ts (servem aos dois APKs), depois distribuir o APK novo.
--
-- O comando do app não muda: upsert por (profile_id, token), no APK antigo (sem
-- push_format) e no novo. A policy device_tokens_owner_all não muda; a função roda como
-- dona da tabela só para apagar a linha do mesmo token. Se a policy recusar a
-- gravação, o comando inteiro é desfeito, inclusive o que o trigger apagou.
--
-- As linhas apagadas são só registros de aparelho: voltam no próximo login.
--
-- Risco aceito: quem souber o token de outro aparelho pode registrá-lo como seu.
-- O token só existe no próprio aparelho e isso não expõe dado da vítima a quem
-- o registrou.
--
-- Rollback comentado no fim do arquivo.
-- =============================================================================

BEGIN;

-- Ninguém grava entre a limpeza e a criação do trigger e do índice.
LOCK TABLE public.device_tokens IN SHARE ROW EXCLUSIVE MODE;

-- 1) Limpeza única.
DELETE FROM public.device_tokens AS t
USING (
  SELECT id,
         row_number() OVER (
           PARTITION BY token
           ORDER BY updated_at DESC, created_at DESC, id DESC
         ) AS posicao
  FROM public.device_tokens
) AS d
WHERE d.id = t.id
  AND d.posicao > 1;

-- 2) Gravar um token tira o mesmo token dos outros perfis.
CREATE OR REPLACE FUNCTION public.device_tokens_single_owner()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
BEGIN
  DELETE FROM public.device_tokens
  WHERE token = NEW.token
    AND profile_id <> NEW.profile_id;
  RETURN NEW;
END;
$$;

REVOKE EXECUTE ON FUNCTION public.device_tokens_single_owner()
  FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS device_tokens_single_owner ON public.device_tokens;
CREATE TRIGGER device_tokens_single_owner
  BEFORE INSERT OR UPDATE OF token, profile_id ON public.device_tokens
  FOR EACH ROW EXECUTE FUNCTION public.device_tokens_single_owner();

-- 3) Garantia no próprio banco, também para duas gravações simultâneas.
CREATE UNIQUE INDEX IF NOT EXISTS device_tokens_token_key
  ON public.device_tokens (token);

-- 4) Formato de push do aparelho. Sem padrão: quem não informa é o APK antigo.
ALTER TABLE public.device_tokens
  ADD COLUMN IF NOT EXISTS push_format smallint;

COMMENT ON COLUMN public.device_tokens.push_format IS
  'Formato de push que o app entende. Nulo: antigo (o sistema mostra). 2: Android só dados.';

-- Conferência: qualquer item fora do esperado desfaz a migration inteira.
DO $check$
DECLARE
  v_table regclass := 'public.device_tokens'::regclass;
  v_fn regprocedure := 'public.device_tokens_single_owner()'::regprocedure;
BEGIN
  IF EXISTS (SELECT 1 FROM public.device_tokens GROUP BY token HAVING count(*) > 1) THEN
    RAISE EXCEPTION 'device_tokens ainda tem token repetido';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_catalog.pg_proc
                 WHERE oid = v_fn AND prosecdef
                   AND proconfig = ARRAY['search_path=public, pg_temp']) THEN
    RAISE EXCEPTION 'função do trigger sem SECURITY DEFINER ou search_path fixo';
  END IF;
  IF has_function_privilege('anon', v_fn, 'EXECUTE')
    OR has_function_privilege('authenticated', v_fn, 'EXECUTE')
    OR EXISTS (SELECT 1 FROM pg_catalog.pg_proc f,
                 aclexplode(COALESCE(f.proacl, acldefault('f', f.proowner))) a
               WHERE f.oid = v_fn AND a.grantee = 0) THEN
    RAISE EXCEPTION 'EXECUTE inesperado na função do trigger';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_catalog.pg_trigger
                 WHERE tgrelid = v_table AND tgname = 'device_tokens_single_owner'
                   AND tgfoid = v_fn AND tgenabled = 'O') THEN
    RAISE EXCEPTION 'trigger de dono único ausente ou desligado';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_catalog.pg_index
                 WHERE indexrelid = to_regclass('public.device_tokens_token_key')
                   AND indrelid = v_table AND indisunique AND indisvalid
                   AND indnatts = 1) THEN
    RAISE EXCEPTION 'índice único por token ausente';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_catalog.pg_attribute
                 WHERE attrelid = v_table AND attname = 'push_format'
                   AND atttypid = 'smallint'::regtype
                   AND NOT attnotnull AND NOT atthasdef AND NOT attisdropped) THEN
    RAISE EXCEPTION 'coluna push_format ausente ou fora do formato';
  END IF;
  IF NOT (SELECT relrowsecurity FROM pg_catalog.pg_class WHERE oid = v_table) THEN
    RAISE EXCEPTION 'RLS desligada em device_tokens';
  END IF;
END
$check$;

COMMIT;

-- =============================================================================
-- ROLLBACK (volta ao comportamento anterior). As linhas apagadas pela limpeza e
-- pelo trigger não voltam por aqui: o app as recria no próximo login.
--
-- Antes de apagar a coluna, republicar o push.ts anterior (o atual a consulta) e
-- não ter APK novo em uso (ele a grava).
--
-- BEGIN;
-- ALTER TABLE public.device_tokens DROP COLUMN IF EXISTS push_format;
-- DROP TRIGGER IF EXISTS device_tokens_single_owner ON public.device_tokens;
-- DROP FUNCTION IF EXISTS public.device_tokens_single_owner();
-- DROP INDEX IF EXISTS public.device_tokens_token_key;
-- COMMIT;
-- =============================================================================
