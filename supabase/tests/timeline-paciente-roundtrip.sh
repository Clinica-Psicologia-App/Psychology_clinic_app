#!/usr/bin/env bash
# Idempotência + rollback + reaplicação da M3 (linha do tempo), SÓ no Supabase LOCAL.
# Rodar da raiz do worktree: bash supabase/tests/timeline-paciente-roundtrip.sh
set -euo pipefail
C=supabase_db_App_Clinica_Psicologia
M=supabase/migrations/20261206120200_timeline_paciente_so_proprio.sql
T=supabase/tests/timeline-paciente-tests.sql
psql_() { docker exec -i "$C" psql -U postgres -v ON_ERROR_STOP=1 -At "$@"; }
state() { psql_ -c "select (select count(*) from pg_trigger where tgname='trg_timeline_events_guard_writes' and not tgisinternal), pg_get_expr(polqual, polrelid) like '%shared_with_patient%' from pg_policy where polrelid='public.patient_timeline_events'::regclass and polname='patient_timeline_events_select'" 2>/dev/null; }
rb() { sed -n '/^-- ROLLBACK-BEGIN/,/^-- ROLLBACK-END/p' "$1" | sed '1d;$d' | sed 's/^--   //' | psql_ >/dev/null 2>&1; }
ap() { psql_ < "$1" >/dev/null 2>&1; }
want() { [ "$1" = "$2" ] || { echo "FALHA $3: obtido $1, esperado $2"; exit 1; }; }
rb "$M"; want "$(state)" "0|f" "estado base (rollback)"
if psql_ < $T >/dev/null 2>&1; then echo "FALHA: teste passou sem a migration"; exit 1; fi
ap "$M"; A=$(state); ap "$M"; want "$(state)" "$A" "idempotência"; want "$A" "1|t" "aplicada"
psql_ < $T | grep "OK:" | sed 's/^/aplicada: /'
rb "$M"; want "$(state)" "0|f" "rollback"
if psql_ < $T >/dev/null 2>&1; then echo "FALHA: teste passou após o rollback"; exit 1; fi
ap "$M"; want "$(state)" "1|t" "reaplicação"
psql_ < $T | grep "OK:" | sed 's/^/reaplicada: /'
echo "OK: idempotência, rollback, reaplicação"
