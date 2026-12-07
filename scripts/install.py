"""Install the latest successful build on the phone through the running Sideloadly.

Requires one manual install of the app in the Sideloadly window first, which creates
the record this script reuses. Relies on Sideloadly internals (unofficial), so a
Sideloadly update may break it. The database is backed up before every write.
"""
import datetime
import hashlib
import os
import secrets
import shutil
import sqlite3
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.request

APP_NAME = "Showcase"
LOCAL = os.environ["LOCALAPPDATA"]
DB = os.path.join(LOCAL, "Sideloadly", "installations.db")
BACKUP = os.path.join(LOCAL, "Sideloadly", "installations.backup.db")
CACHE = os.path.join(LOCAL, "cache", "sideloadly")
ENQUEUE_URL = "http://127.0.0.1:28811/enqueue?id={}"


def run(*args):
    return subprocess.run(args, check=True, capture_output=True, text=True).stdout.strip()


def download_latest(folder):
    repo = run("git", "remote", "get-url", "origin").removesuffix(".git").split("github.com/")[1]
    run_id = run("gh", "run", "list", "-R", repo, "--workflow", "build.yml", "--status", "success",
                 "--branch", "main", "--limit", "1", "--json", "databaseId", "--jq", ".[0].databaseId")
    run("gh", "run", "download", run_id, "-R", repo, "-n", "Showcase-ipa", "-D", folder)
    return os.path.join(folder, "Showcase.ipa")


def use_ipa(con, installation, ipa, now):
    """Point the installation at this IPA, storing a copy the way Sideloadly does."""
    with open(ipa, "rb") as file:
        digest = hashlib.md5(file.read())
    name = digest.hexdigest() + ".ipa"
    shutil.copyfile(ipa, os.path.join(CACHE, name))
    row = con.execute("select id from stored_files where stored_name=?", (name,)).fetchone()
    if row:
        file_id = row[0]
    else:
        file_id = con.execute(
            "insert into stored_files (created_at, updated_at, stored_name, nickname, ext, size, hash, uncached_path)"
            " select ?, ?, ?, nickname, ext, ?, ?, uncached_path from stored_files"
            " where id=(select ipa_id from installations where id=?)",
            (now, now, name, os.path.getsize(ipa), digest.digest(), installation),
        ).lastrowid
    con.execute("update installations set ipa_id=? where id=?", (file_id, installation))


def enqueue(installation):
    """Queue the install, opening Sideloadly if it is closed (it owns the local port)."""
    url = ENQUEUE_URL.format(installation)
    try:
        urllib.request.urlopen(url, timeout=10).read()
        return
    except urllib.error.URLError:
        folder = os.path.join(LOCAL, "Sideloadly")
        subprocess.Popen([os.path.join(folder, "sideloadly.exe")], cwd=folder,
                         creationflags=subprocess.DETACHED_PROCESS)
    for attempt in range(10):
        time.sleep(3)
        try:
            urllib.request.urlopen(url, timeout=10).read()
            return
        except urllib.error.URLError:
            if attempt == 9:
                raise


def main():
    con = sqlite3.connect(DB, timeout=10)
    found = con.execute(
        "select id from installations where name=? and deleted_at is null order by id desc", (APP_NAME,)
    ).fetchone()
    if not found:
        sys.exit(f"{APP_NAME} is not recorded yet: install it once from the Sideloadly window")
    installation = found[0]

    def state():
        return con.execute(
            "select last_updated, last_error, failures_count from installations where id=?", (installation,)
        ).fetchone()

    with tempfile.TemporaryDirectory() as folder:
        ipa = download_latest(folder)
        backup = sqlite3.connect(BACKUP)
        con.backup(backup)
        backup.close()

        before = state()
        now = datetime.datetime.now().astimezone().isoformat(sep=" ")
        use_ipa(con, installation, ipa, now)
        con.execute(
            "update installations set enqueued_at=?, enqueue_token=?, updated_at=?, last_error='',"
            " failures_count=0 where id=?",
            (now, secrets.token_hex(16), now, installation),
        )
        con.commit()

    enqueue(installation)
    for _ in range(36):
        time.sleep(5)
        last_updated, error, failures = state()
        if last_updated != before[0]:
            print("installed at", last_updated)
            return
        if error or failures:
            sys.exit(f"failed: {error}")
    sys.exit("no result after 3 minutes; check that the phone is connected and Sideloadly is running")


if __name__ == "__main__":
    main()
