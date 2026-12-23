"""project-state.py — chats of codex/agy in the project (see project-memory.sh).

  project-state.py codex|agy HOME REAL PROJECT [OLD_PATH ...]

HOME is the project's own state dir, REAL the shared one (~/.codex, ~/.gemini).
First run: copies the project's chats from REAL. Later runs: if the project has
moved since, updates the absolute paths these tools look their chats up by.
OLD_PATHs are paths the project had before (importing chats by hand).
"""
import glob, json, os, shutil, sqlite3, sys, tempfile, urllib.parse
from contextlib import closing

tool, home, real, proj, *olds = sys.argv[1:]
MARK = os.path.join(home, ".project-path")


def write(path, text):
    with open(path + ".tmp", "w") as f:
        f.write(text)
    os.replace(path + ".tmp", path)


def codex_cwd(path):
    try:
        with open(path) as f:
            return json.loads(f.readline())["payload"].get("cwd")
    except (OSError, ValueError, KeyError):
        return None


def codex_import(paths):
    src = os.path.join(real, "sessions")
    for f in glob.glob(src + "/**/*.jsonl", recursive=True):
        dst = os.path.join(home, "sessions", os.path.relpath(f, src))
        if codex_cwd(f) in paths and not os.path.exists(dst):
            os.makedirs(os.path.dirname(dst), exist_ok=True)
            shutil.copy2(f, dst)


def codex_move(old, new):
    # codex resumes only chats whose cwd is the current folder, and finds their
    # files through the absolute paths in its index
    a, b = ('"cwd":' + json.dumps(p, ensure_ascii=False) for p in (old, new))
    for f in glob.glob(home + "/sessions/**/*.jsonl", recursive=True):
        st = os.stat(f)
        with open(f, newline="") as h:
            text = h.read()
        if a in text:
            write(f, text.replace(a, b))
            os.utime(f, ns=(st.st_atime_ns, st.st_mtime_ns))
    for f in glob.glob(home + "/state_*.sqlite"):
        with closing(sqlite3.connect(f)) as db, db:
            db.execute("update threads set cwd=? where cwd=?", (new, old))
            db.execute(
                "update threads set rollout_path=?||substr(rollout_path,?) where substr(rollout_path,1,?)=?",
                (new, len(old) + 1, len(old) + 1, old + "/"))


def agy_last(change):
    path = home + "/antigravity-cli/cache/last_conversations.json"
    try:
        with open(path) as f:
            last = json.load(f)
    except (OSError, ValueError):
        last = {}
    change(last)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    write(path, json.dumps(last, indent=2))


def agy_import(paths):
    src, dst = real + "/antigravity-cli/", home + "/antigravity-cli/"
    if not os.path.exists(src + "conversation_summaries.db"):
        return
    uris = {"file://" + urllib.parse.quote(p) for p in paths}
    # read a copy: sqlite can't open a WAL database in a read-only dir
    with tempfile.TemporaryDirectory() as tmp:
        for f in glob.glob(src + "conversation_summaries.db*"):
            if not f.endswith("-shm"):
                shutil.copy(f, tmp)
        with closing(sqlite3.connect(tmp + "/conversation_summaries.db")) as db:
            rows = db.execute("select conversation_id, workspace_uris from conversation_summaries order by last_modified_time").fetchall()
    ids = [i for i, u in rows if uris & set(json.loads(u or "[]"))]
    ids = [i for i in ids if os.path.exists(src + "conversations/%s.db" % i)]
    for i in ids:
        for rel in ("conversations/%s.db", "conversations/%s.db-wal", "annotations/%s.pbtxt", "brain/%s"):
            s, d = src + rel % i, dst + rel % i
            if os.path.exists(s) and not os.path.exists(d):
                os.makedirs(os.path.dirname(d), exist_ok=True)
                (shutil.copytree if os.path.isdir(s) else shutil.copy2)(s, d)
    if ids:
        agy_last(lambda last: last.setdefault(proj, ids[-1]))


def agy_move(old, new):
    def change(last):
        if old in last:
            last[new] = last.pop(old)
    agy_last(change)


do_import, do_move = {"codex": (codex_import, codex_move), "agy": (agy_import, agy_move)}[tool]
before = None
if os.path.exists(MARK):
    with open(MARK) as f:
        before = f.read()
if before is None or olds:
    do_import({proj, *olds})
for old in ([before] if before else []) + olds:
    if old != proj:
        do_move(old, proj)
if before != proj:
    write(MARK, proj)
