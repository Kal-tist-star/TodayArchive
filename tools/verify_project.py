"""Check this project bundle's wiring; does not compile ArkTS or create a HAP."""
import json
from pathlib import Path
import sys

root = Path(__file__).resolve().parent.parent
main = root / "entry/src/main"
load = lambda p: json.loads((root / p).read_text(encoding="utf-8"))
app = load("AppScope/app.json5")["app"]
build = load("build-profile.json5")
prod = build["app"]["products"][0]
m = load("entry/src/main/module.json5")["module"]
pages = load("entry/src/main/resources/base/profile/main_pages.json")["src"]
manifest = m["abilities"][0]

checks = {
    "API 20/OpenHarmony product": prod["compileSdkVersion"] == 20 and prod["compatibleSdkVersion"] == 20 and prod["runtimeOS"] == "OpenHarmony",
    "bundle name": app["bundleName"] == "com.example.todayarchive",
    "module registered": any(i["name"] == "entry" and i["srcPath"] == "./entry" for i in build["modules"]),
    "Stage mode": load("entry/build-profile.json5")["apiType"] == "stageMode",
    "entry ability source": (main / manifest["srcEntry"]).is_file(),
    "page routes resolve": all((main / "ets" / (p + ".ets")).is_file() for p in pages),
    "EntryAbility matches mainElement": m["mainElement"] == manifest["name"] == "EntryAbility",
    "launch icon (app + module)": all((root / p).is_file() for p in [
        "AppScope/resources/base/media/app_icon.png",
        "entry/src/main/resources/base/media/app_icon.png",
    ]),
    "both build scripts present": all((root / p).is_file() for p in ["hvigorfile.ts", "entry/hvigorfile.ts"]),
    "no internet permission": all(p["name"] != "ohos.permission.INTERNET" for p in m.get("requestPermissions", [])),
}
for label, ok in checks.items():
    print(("PASS" if ok else "FAIL") + " " + label)
print("Static project checks only; this is not an ArkTS build, signing or device test.")
sys.exit(0 if all(checks.values()) else 1)
