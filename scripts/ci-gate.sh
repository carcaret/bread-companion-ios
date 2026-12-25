#!/bin/bash
# ¿Hace falta volver a pasar los tests? En master no, si el commit es una PR fusionada cuyo
# último commit tiene exactamente el mismo árbol (los mismos ficheros, byte a byte) y su run de
# este workflow terminó bien: el código ya está probado. Tampoco se espera a compilar la release:
# se publica la .ipa que dejó ese run, mientras GitHub la guarde (7 días; después, se compila).
#
# Cualquier otra cosa (una PR, un push directo a master, una PR fusionada sin estar al día con
# master, o cuyo run falló) pasa todos los tests. Deja en $GITHUB_OUTPUT tested=true|false y, si hay
# .ipa que publicar, ipa_run (el id del run de la PR) e ipa_build (su número, el de compilación de
# esa .ipa), y el motivo en el resumen del run.
set -euo pipefail

repo=$GITHUB_REPOSITORY
sha=$GITHUB_SHA

decide() {
    echo "tested=$1" >> "$GITHUB_OUTPUT"
    echo "$2"
    echo "**Tests**: $2" >> "$GITHUB_STEP_SUMMARY"
    exit 0
}

[ "$GITHUB_EVENT_NAME" = push ] || decide false "se pasan todos (es una PR)."

pr=$(gh api "repos/$repo/commits/$sha/pulls" --jq '[.[] | select(.merged_at != null)][0] | "\(.number) \(.head.sha)"' || true)
[ -n "$pr" ] && [ "$pr" != "null null" ] || decide false "se pasan todos (push a master que no viene de una PR)."
read -r number head <<< "$pr"

tree=$(gh api "repos/$repo/git/commits/$sha" --jq .tree.sha)
head_tree=$(gh api "repos/$repo/git/commits/$head" --jq .tree.sha)
[ "$tree" = "$head_tree" ] \
    || decide false "se pasan todos (la PR #$number no estaba al día con master: el árbol fusionado no es el probado)."

run=$(gh api "repos/$repo/actions/workflows/build.yml/runs?head_sha=$head&event=pull_request&status=success" \
    --jq '.workflow_runs[0] | select(. != null) | "\(.id) \(.run_number)"')
[ -n "$run" ] || decide false "se pasan todos (el run de la PR #$number para ${head:0:7} no terminó bien)."

read -r run_id run_number <<< "$run"
tested="ya pasaron en la PR #$number (${head:0:7}, mismo árbol que este commit)"

ipas=$(gh api "repos/$repo/actions/runs/$run_id/artifacts?name=ipa" --jq '[.artifacts[] | select(.expired | not)] | length')
[ "$ipas" -gt 0 ] || decide true "$tested: solo se compila y se publica (la .ipa de la PR ya no está)."

echo "ipa_run=$run_id" >> "$GITHUB_OUTPUT"
echo "ipa_build=$run_number" >> "$GITHUB_OUTPUT"
decide true "$tested: se publica su .ipa, la compilación $run_number."
