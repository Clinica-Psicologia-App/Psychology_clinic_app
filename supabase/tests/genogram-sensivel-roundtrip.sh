#!/usr/bin/env bash
# Idempotência + rollback + reaplicação das DUAS migrations do genograma sensível (M1 e M2),
# SÓ no Supabase LOCAL. Rodar da raiz do worktree: bash supabase/tests/genogram-sensivel-roundtrip.sh
set -euo pipefail
C=supabase_db_App_Clinica_Psicologia
M1=supabase/migrations/20261206120000_genogram_sensivel_so_equipe.sql
M2=supabase/migrations/20261206120100_genogram_notes_so_funcao.sql
T=supabase/tests/genogram-sensivel-tests.sql
psql_() { docker exec -i "$C" psql -U postgres -v ON_ERROR_STOP=1 -At "$@"; }
state() { psql_ -c "select has_column_privilege('authenticated','public.genogram_people','notes','SELECT'), (select count(*) from pg_trigger where tgname like '%guard_patient' and not tgisinternal), to_regprocedure('public.get_genogram_notes(uuid)') is not null, pg_get_functiondef('public.delete_genogram_person(uuid)'::regprocedure) like '%v_is_patient%'" 2>/dev/null; }
rb() { sed -n '/^-- ROLLBACK-BEGIN/,/^-- ROLLBACK-END/p' "$1" | sed '1d;$d' | sed 's/^--   //' | psql_ >/dev/null 2>&1; }
ap() { psql_ < "$1" >/dev/null 2>&1; }
want() { [ "$1" = "$2" ] || { echo "FALHA $3: obtido $1, esperado $2"; exit 1; }; }
# estado limpo: remove M2 e M1 se já aplicadas
rb "$M2"; rb "$M1"; want "$(state)" "t|0|f|f" "estado base (rollback M2+M1)"
# M1 sozinha (+ idempotência)
ap "$M1"; A=$(state); ap "$M1"; want "$(state)" "$A" "idempotência M1"; want "$A" "t|3|t|t" "M1"
psql_ -v m2=0 < $T | grep "OK:" | sed 's/^/M1 sozinha: /'
# M2 (+ idempotência)
ap "$M2"; B=$(state); ap "$M2"; want "$(state)" "$B" "idempotência M2"; want "$B" "f|3|t|t" "M1+M2"
psql_ -v m2=1 < $T | grep "OK:" | sed 's/^/M1+M2: /'
# rollback da M2 volta ao estado só-M1; rollback da M1 volta à base
rb "$M2"; want "$(state)" "t|3|t|t" "rollback M2"
psql_ -v m2=0 < $T | grep "OK:" >/dev/null || { echo "FALHA: M1 sozinha após rollback da M2"; exit 1; }
rb "$M1"; want "$(state)" "t|0|f|f" "rollback M1"
if psql_ -v m2=0 < $T >/dev/null 2>&1; then echo "FALHA: teste passou sem as migrations"; exit 1; fi
# reaplicação final: M1+M2 = estado atual
ap "$M1"; ap "$M2"; want "$(state)" "f|3|t|t" "reaplicação M1+M2"
psql_ -v m2=1 < $T | grep "OK:" | sed 's/^/reaplicação M1+M2: /'
echo "OK: idempotência, rollback de cada uma, reaplicação"
