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

mkdir -p .work/connection-proof
runner_ip=$(curl -4 --fail --silent --show-error --max-time 10 --retry 3 https://checkip.amazonaws.com)
python3 - "$runner_ip" "$example/composition.yaml" > .work/connection-proof/composition.yaml <<'PY'
import ipaddress
from pathlib import Path
import sys

address = ipaddress.IPv4Address(sys.argv[1].strip())
if not address.is_global:
    raise ValueError("The runner address must be a public IPv4 address")
source = Path(sys.argv[2]).read_text()
needle = '                  version: "18"\n'
assert source.count(needle) == 1, "Expected one PostgreSQL version field"
sys.stdout.write(source.replace(needle, needle + f'                  ipFilter:\n                    - "{address}/32"\n'))
PY
"$KUBECTL" apply -f .work/connection-proof/composition.yaml
echo 'Database network access is restricted to this runner IPv4 /32'
sed "s/name: application-postgres$/name: $PROOF_NAME/" "$example/postgresql.yaml" > .work/connection-proof/postgresql.yaml
trap '"$KUBECTL" delete -f .work/connection-proof/postgresql.yaml --ignore-not-found --wait=false' EXIT
"$KUBECTL" apply -f .work/connection-proof/postgresql.yaml
"$KUBECTL" -n default wait "postgresql.example.exoscale.ch/$PROOF_NAME" --for=condition=Ready --timeout=15m

sed "s/connection-secret/${PROOF_NAME}-connection/g" cluster/connection-proof/client.yaml | "$KUBECTL" apply -f -
if ! "$KUBECTL" -n default wait job/pr52-postgres-client --for=condition=Complete --timeout=5m; then
  "$KUBECTL" -n default logs job/pr52-postgres-client || true
  exit 1
fi
client_pod=$("$KUBECTL" -n default get pods -l job-name=pr52-postgres-client --field-selector=status.phase=Succeeded -o jsonpath='{.items[0].metadata.name}')
"$KUBECTL" -n default logs "$client_pod" | tee .work/connection-proof/sql.txt
grep -Eq '^application\|application\|t\|TLSv1\.[23]$' .work/connection-proof/sql.txt
python3 cluster/connection-proof/jdbc.py | tee .work/connection-proof/jdbc.txt
grep -Eq '^application\|application\|true\|TLSv1\.[23]$' .work/connection-proof/jdbc.txt

{
  echo '### Real PostgreSQL connection'
  echo 'All connection settings came from the generated Secret, with certificate and hostname verification.'
  echo '```text'
  cat .work/connection-proof/sql.txt
  echo '```'
  echo '### Real JDBC connection'
  echo 'The JDBC URI and CA came from the generated Secret, with only sslmode strengthened to verify-full.'
  echo '```text'
  cat .work/connection-proof/jdbc.txt
  echo '```'
} >> "$GITHUB_STEP_SUMMARY"
