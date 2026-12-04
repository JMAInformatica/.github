#!/usr/bin/env bash
# nuget-auth: token só como segredo BuildKit, nunca build-arg.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
WF="$ROOT/.github/workflows/docker-publish.yml"
README="$ROOT/README.md"

fail() {
  echo "FALHOU: $*" >&2
  exit 1
}

grep -A4 -E '^      nuget-auth:' "$WF" | grep -q 'type: boolean' || fail "input nuget-auth sem type: boolean"
grep -A4 -E '^      nuget-auth:' "$WF" | grep -q 'default: false' || fail "input nuget-auth sem default: false"

n="$(grep -c -E '^[[:space:]]+secrets:' "$WF" || true)"
[[ "$n" == 2 ]] || fail "esperado 2 linhas secrets:, achei $n"
while IFS= read -r line; do
  [[ "$line" == *'inputs.nuget-auth &&'* && "$line" == *'nuget_token='* ]] || fail "secrets: fora do padrão: $line"
done < <(grep -E '^[[:space:]]+secrets:' "$WF")

if grep -n -E '^[[:space:]]+build-args:.*(token|nuget)' "$WF"; then
  fail "build-args referencia token/nuget"
fi

grep -A12 -E 'name: Testar imagem' "$WF" | grep -E 'NUGET_GITHUB_TOKEN:.*inputs\.nuget-auth' >/dev/null ||
  fail "Testar imagem sem NUGET_GITHUB_TOKEN condicionado a inputs.nuget-auth"

grep -q 'nuget-auth' "$README" || fail "README sem nuget-auth"
grep -qF -e '--mount=type=secret,id=nuget_token' "$README" || fail "README sem --mount=type=secret,id=nuget_token"

echo "nuget-auth confere."
