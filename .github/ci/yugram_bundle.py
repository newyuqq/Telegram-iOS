"""Configure the unsigned YuGram build and verify its installed identities."""
import json
import os
import pathlib
import plistlib
import re
import sys
import zipfile

BUNDLE_ID = "com.newyuqq.yugram"


def configure():
    config = json.loads(pathlib.Path('build-system/appstore-configuration.json').read_text())
    app_id, app_hash = os.getenv('API_ID', ''), os.getenv('API_HASH', '')
    # A personal signing profile may not provision either Apple service.
    config.update(bundle_id=BUNDLE_ID, enable_siri=False, enable_icloud=False)
    if app_id or app_hash:
        if not (re.fullmatch(r'[1-9][0-9]{0,9}', app_id) and re.fullmatch('[0-9a-fA-F]{32}', app_hash)):
            raise SystemExit("Set both TELEGRAM_API_ID and TELEGRAM_API_HASH.")
        config.update(api_id=app_id, api_hash=app_hash)
    else:
        print("::notice::Test build using upstream CI settings. For personal use configure TELEGRAM_API_ID and TELEGRAM_API_HASH.")
    (pathlib.Path(os.environ['RUNNER_TEMP']) / 'config.json').write_text(json.dumps(config))


def verify(path):
    with zipfile.ZipFile(path) as ipa:
        root = "Payload/Telegram.app/"
        def identifier(name):
            return plistlib.loads(ipa.read(name))["CFBundleIdentifier"]

        if identifier(root + "Info.plist") != BUNDLE_ID:
            raise SystemExit("Incorrect YuGram bundle identifier")
        seen = set()
        for name in ipa.namelist():
            if not name.startswith(root) or not name.endswith((".appex/Info.plist", ".app/Info.plist")):
                continue
            if name == root + "Info.plist":
                continue
            value = identifier(name)
            if not value.startswith(BUNDLE_ID + ".") or value in seen:
                raise SystemExit(f"Bad or duplicate bundle identifier in {name}: {value}")
            seen.add(value)
        print(f"{BUNDLE_ID} verified with {len(seen)} embedded apps and extensions")


if __name__ == "__main__":
    if len(sys.argv) == 1:
        configure()
    else:
        verify(sys.argv[1])
