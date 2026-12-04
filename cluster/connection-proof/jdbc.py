import base64
import json
import os
from pathlib import Path
import subprocess
import tempfile


secret = json.loads(subprocess.check_output([
    os.environ["KUBECTL"], "-n", "default", "get", "secret",
    os.environ["PROOF_NAME"] + "-connection", "-o", "json",
], text=True))["data"]
with tempfile.TemporaryDirectory() as directory:
    ca = Path(directory) / "clusterCA"
    ca.write_bytes(base64.b64decode(secret["clusterCA"], validate=True))
    ca.chmod(0o600)
    env = {
        "PATH": os.environ["PATH"],
        "JDBC_URI": base64.b64decode(secret["jdbc-uri"], validate=True).decode(),
        "JDBC_CA_FILE": str(ca),
    }
    subprocess.run([
        "java", "-cp", ".work/connection-proof/postgresql.jar:.work/connection-proof/jdbc-classes",
        "JdbcProof",
    ], env=env, check=True, timeout=90)
