#!/usr/bin/env bash
# PERFIS_RLS: roda tudo no banco LOCAL, sempre dentro de UMA transação com ROLLBACK (nada fica gravado).
# A migration e o bloco de rollback têm BEGIN/COMMIT próprios; aqui eles são retirados para caber na
# transação externa (o script confere que cada um tem exatamente 1 BEGIN e 1 COMMIT).
#   1) escopo: a migration só muda a policy de leitura de profiles, cria 2 funções e 1 gatilho;
#   2) testes com a migration aplicada;
#   3) contraprova: sem a migration, os casos de isolamento e de ataque TÊM de falhar;
#   4) rollback: o bloco ROLLBACK-BEGIN/END volta policies/funções/gatilhos exatamente ao estado anterior;
#   5) EXPLAIN ANALYZE com volume (10 clínicas, ~20 mil perfis), policy nova x antiga.
# Uso (raiz do repo, stack local no ar e na última migration): bash supabase/tests/perfis-rls-roundtrip.sh
set -u -o pipefail
DB=supabase_db_App_Clinica_Psicologia
MIG=supabase/migrations/20261208120000_perfis_leitura_restrita.sql
TESTS=supabase/tests/perfis-rls-tests.sql
psql_db() { docker exec -i "$DB" psql -U postgres -X -q -v ON_ERROR_STOP=1 "$@"; }
fail=0
ok()   { echo "OK: $*"; }
bad()  { echo "FALHA: $*"; fail=1; }

# Migration e rollback sem o BEGIN/COMMIT próprios (só as linhas exatas "BEGIN;" e "COMMIT;").
strip_tx() { sed '/^BEGIN;$/d;/^COMMIT;$/d'; }
[ "$(grep -c '^BEGIN;$' "$MIG")" = 1 ] && [ "$(grep -c '^COMMIT;$' "$MIG")" = 1 ] \
  && ok "migration com 1 BEGIN e 1 COMMIT" || bad "migration deve ter exatamente 1 BEGIN; e 1 COMMIT;"
MIG_BODY=$(strip_tx < "$MIG")
RB=$(sed -n '/-- ROLLBACK-BEGIN/,/-- ROLLBACK-END/p' "$MIG" | sed '1d;$d' | sed 's/^--   //')
[ "$(printf '%s\n' "$RB" | grep -c '^BEGIN;$')" = 1 ] && [ "$(printf '%s\n' "$RB" | grep -c '^COMMIT;$')" = 1 ] \
  && ok "bloco ROLLBACK com BEGIN/COMMIT" || bad "bloco ROLLBACK deve ter BEGIN; e COMMIT;"
RB_BODY=$(printf '%s\n' "$RB" | strip_tx)

# Retrato do catálogo: policies, funções (assinatura, ACL, corpo, config), gatilhos, grants, RLS.
snap() { cat <<SQL
INSERT INTO _snap
  SELECT '$1', 'policy ' || schemaname || '.' || tablename || ' ' || policyname || ' ' || cmd || ' ' || roles::text
    || ' ' || coalesce(qual, '') || ' ' || coalesce(with_check, '') FROM pg_policies
  UNION ALL SELECT '$1', 'func ' || p.oid::regprocedure::text || ' ' || coalesce(p.proacl::text, '') || ' '
    || md5(p.prosrc) || ' ' || p.prosecdef || ' ' || coalesce(p.proconfig::text, '')
    FROM pg_proc p WHERE p.pronamespace IN ('public'::regnamespace, 'auth'::regnamespace)
  UNION ALL SELECT '$1', 'trigger ' || tgrelid::regclass::text || ' ' || tgname || ' ' || tgenabled::text || ' ' || tgfoid::regprocedure::text
    FROM pg_trigger WHERE NOT tgisinternal
  UNION ALL SELECT '$1', 'grant ' || table_schema || '.' || table_name || ' ' || grantee || ' ' || privilege_type
    FROM information_schema.table_privileges WHERE table_schema IN ('public', 'auth')
  UNION ALL SELECT '$1', 'colgrant ' || table_schema || '.' || table_name || '.' || column_name || ' ' || grantee || ' ' || privilege_type
    FROM information_schema.column_privileges WHERE table_schema = 'public'
  UNION ALL SELECT '$1', 'rls ' || c.oid::regclass::text || ' ' || c.relrowsecurity || ' ' || c.relforcerowsecurity
    FROM pg_class c WHERE c.relnamespace = 'public'::regnamespace AND c.relkind = 'r';
SQL
}
diff_sql() { cat <<SQL
SELECT 'MUDOU ' || CASE WHEN a.item IS NULL THEN 'só-$2' ELSE 'só-$1' END || ': ' || coalesce(a.item, b.item)
FROM (SELECT item FROM _snap WHERE fase = '$1') a
FULL JOIN (SELECT item FROM _snap WHERE fase = '$2') b USING (item)
WHERE a.item IS NULL OR b.item IS NULL ORDER BY 1;
SQL
}

echo "== 1. escopo da migration"
out=$({ echo "BEGIN;"; echo "CREATE TEMP TABLE _snap (fase text, item text);"; snap antes
        printf '%s\n' "$MIG_BODY"; snap depois; diff_sql antes depois; echo "ROLLBACK;"; } | psql_db -At 2>&1)
rc=$?
echo "$out" | grep -v -E "^NOTICE"
[ $rc = 0 ] || bad "psql saiu com $rc no escopo"
extra=$(echo "$out" | grep '^MUDOU' | grep -v -E \
  "policy public\.profiles profiles_select_(clinic_or_self|scoped) |func (patient_visible_profile_ids\(\)|guard_patient_resource_access_writes\(\)) |trigger patient_resource_access trg_patient_resource_access_guard_writes ")
[ -z "$extra" ] && [ "$(echo "$out" | grep -c '^MUDOU')" = 5 ] \
  && ok "só mudaram: policy de leitura de profiles (antiga sai, nova entra), 2 funções e 1 gatilho" \
  || { bad "mudança fora do escopo:"; echo "$extra"; }

echo "== 2. testes com a migration"
out=$({ echo "BEGIN;"; printf '%s\n' "$MIG_BODY"; cat "$TESTS"; } | psql_db -At 2>&1)
rc=$?
echo "$out" | grep -v -i -E "already a transaction in progress|^$|^NOTICE|^0$|^1$"
[ $rc = 0 ] && echo "$out" | grep -q "casos OK" && ok "testes passaram (exit $rc)" || bad "testes (exit $rc)"

echo "== 3. contraprova sem a migration (casos de isolamento e de ataque têm de falhar)"
out=$(psql_db -At -v sem_catalogo=1 -v soft=1 < "$TESTS" 2>&1)
rc=$?
echo "$out" | grep -E "FALHAS|^  - " | head -20
[ $rc != 0 ] || bad "sem a migration o psql deveria sair com erro (saiu $rc)"
for caso in "paciente 1 NÃO lê outra paciente da clínica" "paciente 1 NÃO lê outra psicóloga da clínica" \
            "ATAQUE paciente PATCH released_by para outra paciente" "ATAQUE paciente troca resource_id"; do
  echo "$out" | grep -q -F -- "- $caso" && ok "sem a migration falha: $caso" || bad "contraprova não pegou: $caso"
done

echo "== 4. rollback da migration"
out=$({ echo "BEGIN;"; echo "CREATE TEMP TABLE _snap (fase text, item text);"; snap antes
        printf '%s\n' "$MIG_BODY"; printf '%s\n' "$RB_BODY"; snap depois; diff_sql antes depois
        echo "SELECT 'ROLLBACK_DIFS=' || count(*) FROM (SELECT item FROM _snap WHERE fase='antes' EXCEPT SELECT item FROM _snap WHERE fase='depois'
              UNION ALL (SELECT item FROM _snap WHERE fase='depois' EXCEPT SELECT item FROM _snap WHERE fase='antes')) d;"
        echo "ROLLBACK;"; } | psql_db -At 2>&1)
rc=$?
echo "$out" | grep -v -E "^NOTICE"
[ $rc = 0 ] && echo "$out" | grep -q "^ROLLBACK_DIFS=0$" \
  && ok "catálogo idêntico ao de antes (policies, funções, gatilhos, grants)" || bad "rollback (exit $rc)"

echo "== 5. EXPLAIN ANALYZE com volume (policy nova x antiga)"
VOL=$(cat <<'SQL'
INSERT INTO public.clinics (id, name)
  SELECT ('f9100000-0000-4000-8000-0000000000' || lpad(c::text, 2, '0'))::uuid, 'Clinica Volume ' || c FROM generate_series(1, 10) c;
INSERT INTO auth.users (instance_id, id, aud, role, email)
  SELECT '00000000-0000-0000-0000-000000000000', ('f9200000-0000-4000-8000-' || lpad(n::text, 12, '0'))::uuid,
    'authenticated', 'authenticated', 'vol-' || n || '@esquemacore.test' FROM generate_series(1, 20000) n;
-- por clínica: 20 psicólogas (n % 2000 < 20) e ~1980 pacientes
INSERT INTO public.profiles (id, clinic_id, full_name, email, role, is_active)
  SELECT ('f9200000-0000-4000-8000-' || lpad(n::text, 12, '0'))::uuid,
    ('f9100000-0000-4000-8000-0000000000' || lpad((1 + (n - 1) / 2000)::text, 2, '0'))::uuid,
    'Vol ' || n, 'vol-' || n || '@esquemacore.test',
    CASE WHEN (n - 1) % 2000 < 20 THEN 'psychologist' ELSE 'patient' END::public.profile_role, true
  FROM generate_series(1, 20000) n
ON CONFLICT (id) DO NOTHING;
INSERT INTO public.patients (id, clinic_id, profile_id, responsible_psychologist_id, full_name, birth_date)
  SELECT gen_random_uuid(), pr.clinic_id, pr.id,
    ('f9200000-0000-4000-8000-' || lpad((((n - 1) / 2000) * 2000 + 1 + (n % 20))::text, 12, '0'))::uuid,
    'Pac Vol ' || n, '1990-01-01'
  FROM generate_series(1, 20000) n
  JOIN public.profiles pr ON pr.id = ('f9200000-0000-4000-8000-' || lpad(n::text, 12, '0'))::uuid AND pr.role = 'patient';
INSERT INTO public.therapy_resources (id, clinic_id, title)
  SELECT gen_random_uuid(), c.id, 'Recurso ' || g FROM public.clinics c, generate_series(1, 5) g WHERE c.id::text LIKE 'f91%';
INSERT INTO public.patient_resource_access (patient_id, resource_id, released_by_profile_id)
  SELECT p.id, r.id, p.responsible_psychologist_id
  FROM public.patients p JOIN public.therapy_resources r ON r.clinic_id = p.clinic_id
  WHERE p.clinic_id::text LIKE 'f91%';
ANALYZE public.profiles; ANALYZE public.patients; ANALYZE public.patient_resource_access;
SQL
)
explain_as() { cat <<SQL
SELECT set_config('request.jwt.claim.sub', '$2', true), set_config('request.jwt.claims', '{"sub":"$2","role":"authenticated"}', true);
SET LOCAL ROLE authenticated;
SELECT '[$1] linhas visíveis: ' || count(*) FROM public.profiles;
EXPLAIN (ANALYZE, COSTS OFF, TIMING ON, SUMMARY ON) SELECT id, full_name FROM public.profiles;
RESET ROLE;
SQL
}
PAC=f9200000-0000-4000-8000-000000002100   # paciente da clínica 2
PSI=f9200000-0000-4000-8000-000000002005   # psicóloga da clínica 2
for fase in nova antiga; do
  out=$({ echo "BEGIN;"; printf '%s\n' "$VOL"
          [ $fase = nova ] && printf '%s\n' "$MIG_BODY"
          explain_as "$fase paciente" $PAC; explain_as "$fase psicóloga" $PSI; echo "ROLLBACK;"; } | psql_db -At 2>&1)
  rc=$?
  [ $rc = 0 ] || { bad "EXPLAIN $fase (exit $rc)"; echo "$out" | tail -5; }
  echo "$out" | grep -E "linhas visíveis|InitPlan|SubPlan|Seq Scan on profiles|Index.*profiles|Rows Removed|Execution Time" | sed "s/^/  [$fase] /"
done

echo "== resultado: $([ $fail = 0 ] && echo PASSOU || echo FALHOU)"
exit $fail
