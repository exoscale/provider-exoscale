import json
import os
import re
import subprocess
import tempfile
import time
from pathlib import Path


def exists(command, name):
    services = json.loads(subprocess.check_output(
        command + ["dbaas", "list", "--zone", "ch-gva-2", "--output-format", "json"],
        text=True,
    ))
    if not isinstance(services, list):
        raise ValueError("Unexpected service list")
    matches = [item for item in services if item.get("name") == name]
    if len(matches) > 1 or any(
        item.get("type") != "pg" or item.get("plan") != "hobbyist-2"
        for item in matches
    ):
        raise ValueError("Refusing to delete an unexpected service")
    return bool(matches)


def cleanup(command, name):
    if not re.fullmatch(r"pr52-proof-[0-9]+", name):
        raise ValueError("Refusing a service name outside this proof")
    if not exists(command, name):
        print("No temporary service remains")
        return
    subprocess.run(command + ["dbaas", "delete", name, "--zone", "ch-gva-2", "--force"], check=True)
    for _ in range(30):
        if not exists(command, name):
            print("Temporary service deleted, absence verified")
            return
        time.sleep(5)
    raise TimeoutError("Temporary service deletion was not confirmed")


if __name__ == "__main__":
    key = os.environ["EXOSCALE_API_KEY"]
    secret = os.environ["EXOSCALE_API_SECRET"]
    if not key or not secret:
        raise ValueError("Missing cloud credentials")
    with tempfile.TemporaryDirectory() as directory:
        config = Path(directory) / "exo.toml"
        config.write_text(
            'defaultaccount = "proof"\n[[accounts]]\nname = "proof"\n'
            f"key = {json.dumps(key)}\nsecret = {json.dumps(secret)}\n"
            'defaultZone = "ch-gva-2"\n'
        )
        config.chmod(0o600)
        cleanup(["exo", "--config", str(config), "--use-account", "proof"], os.environ["PROOF_NAME"])
