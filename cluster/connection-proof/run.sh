#!/usr/bin/env bash
set -euo pipefail

[[ "$PROOF_NAME" =~ ^pr52-proof-[0-9]+$ ]]
eval "$(make --no-print-directory build.vars)"
export KUBECTL
UPTEST_CLOUD_CREDENTIALS=$(python3 -c 'import json, os; print(json.dumps({"key": os.environ["EXOSCALE_API_KEY"], "secret": os.environ["EXOSCALE_API_SECRET"]}))')
export UPTEST_CLOUD_CREDENTIALS
bash cluster/test/setup.sh

example=examples/namespaced/dbaas/composition
"$KUBECTL" apply -f "$example/functions.yaml"
"$KUBECTL" wait function function-go-templating function-auto-ready --for=condition=Healthy --timeout=5m
"$KUBECTL" apply -f "$example/definition.yaml"
"$KUBECTL" wait xrd postgresqls.example.exoscale.ch --for=condition=Established --timeout=2m
"$KUBECTL" apply -f "$example/composition.yaml"

mkdir -p .work/connection-proof
sed "s/name: application-postgres$/name: $PROOF_NAME/" "$example/postgresql.yaml" > .work/connection-proof/postgresql.yaml
trap '"$KUBECTL" delete -f .work/connection-proof/postgresql.yaml --ignore-not-found --wait=false' EXIT
"$KUBECTL" apply -f .work/connection-proof/postgresql.yaml
"$KUBECTL" -n default wait "postgresql.example.exoscale.ch/$PROOF_NAME" --for=condition=Ready --timeout=15m

sed "s/connection-secret/${PROOF_NAME}-connection/g" cluster/connection-proof/client.yaml | "$KUBECTL" apply -f -
if ! "$KUBECTL" -n default wait job/pr52-postgres-client --for=condition=Complete --timeout=3m; then
  "$KUBECTL" -n default logs job/pr52-postgres-client || true
  exit 1
fi
"$KUBECTL" -n default logs job/pr52-postgres-client | tee .work/connection-proof/sql.txt
grep -Eq '^application\|application\|t\|TLSv1\.[23]$' .work/connection-proof/sql.txt

{
  echo '### Real PostgreSQL connection'
  echo 'All connection settings came from the generated Secret, with certificate and hostname verification.'
  echo '```text'
  cat .work/connection-proof/sql.txt
  echo '```'
} >> "$GITHUB_STEP_SUMMARY"
