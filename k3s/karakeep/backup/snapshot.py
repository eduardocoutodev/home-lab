import os
import shutil
import sqlite3
from contextlib import closing
from pathlib import Path


source = Path("/data")
destination = Path("/backup")
os.umask(0o077)

with (
    closing(sqlite3.connect(f"file:{source / 'db.db'}?mode=ro", uri=True)) as live,
    closing(sqlite3.connect(destination / "db.db")) as snapshot,
):
    live.backup(snapshot)
    if snapshot.execute("PRAGMA quick_check").fetchall() != [("ok",)]:
        raise RuntimeError("The SQLite backup failed its integrity check")

    asset_count = 0
    for user_id, asset_id, expected_size in snapshot.execute("SELECT userId, id, size FROM assets"):
        asset_directory = Path(user_id, asset_id)
        if asset_directory.is_absolute() or asset_directory.parts != (user_id, asset_id) or ".." in asset_directory.parts:
            raise RuntimeError("Invalid asset path in the database")

        original_dir = source / "assets" / asset_directory
        backup_dir = destination / "assets" / asset_directory
        backup_dir.mkdir(parents=True, exist_ok=True)
        for filename in ("asset.bin", "metadata.json"):
            original = original_dir / filename
            before = original.stat()
            copied = Path(shutil.copyfile(original, backup_dir / filename))
            after = original.stat()
            if (before.st_size, before.st_mtime_ns) != (after.st_size, after.st_mtime_ns):
                raise RuntimeError("An asset changed during the snapshot; retry the backup")
            if copied.stat().st_size != before.st_size:
                raise RuntimeError("An asset copy did not match its source size")
            if filename == "asset.bin" and expected_size and before.st_size != expected_size:
                raise RuntimeError("An asset did not match the SQLite snapshot")
        asset_count += 1

    bookmark_count = snapshot.execute("SELECT COUNT(*) FROM bookmarks").fetchone()[0]
    print(f"SQLite snapshot validated with {bookmark_count} bookmarks and {asset_count} assets.")
