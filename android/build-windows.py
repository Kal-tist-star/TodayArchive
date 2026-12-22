"""Compile Android with official Windows SDK tools without Gradle.

No signing credential is embedded; defaults to a local test key. Public builds
must explicitly supply the release keystore, alias and password environment.
"""
import hashlib
import os
import pathlib
import shutil
import subprocess
import tempfile
import zipfile

ROOT = pathlib.Path(__file__).resolve().parent
SDK = pathlib.Path(os.environ.get("ANDROID_SDK_ROOT") or os.environ.get("ANDROID_HOME") or "")
JDK = pathlib.Path(os.environ.get("JAVA_HOME") or "")
BT = SDK / "build-tools" / "35.0.0"
PLATFORM = SDK / "platforms" / "android-35" / "android.jar"
ASSETS = ROOT.parent / "entry" / "src" / "main" / "resources" / "rawfile"
ICON = ROOT.parent / "AppScope" / "resources" / "base" / "media" / "app_icon.png"
APP = ROOT / "app" / "src" / "main"
OUTPUT = ROOT / "build"
JAVA = JDK / "bin" / "java.exe"
JAVAC = JDK / "bin" / "javac.exe"
KEYTOOL = JDK / "bin" / "keytool.exe"

def run(args, *, capture=False):
    return subprocess.run([str(a) for a in args], check=True, text=True,
                          capture_output=capture).stdout

def main():
    if not all(p.is_file() for p in [PLATFORM, JAVA, JAVAC, KEYTOOL, BT/"aapt2.exe",
                                      BT/"zipalign.exe", BT/"lib"/"d8.jar", BT/"lib"/"apksigner.jar", ICON]):
        raise SystemExit("Set JAVA_HOME and ANDROID_SDK_ROOT to JDK 17 and Android SDK Platform 35 / Build Tools 35.0.0.")
    release = os.environ.get("ARCHIVE_SIGNING_KEYSTORE")
    if os.environ.get("ARCHIVE_REQUIRE_RELEASE_SIGNING") == "1" and not release:
        raise SystemExit("Release signing is required.")
    OUTPUT.mkdir(exist_ok=True)
    out = OUTPUT / ("TodayArchive-Android-1.1.1-beta.apk" if release else "TodayArchive-Android-1.1.1-beta-test.apk")
    with tempfile.TemporaryDirectory(prefix="stage-", dir=OUTPUT) as path:
        stage = pathlib.Path(path)
        for d in ("classes", "dex", "assets", "res"):
            (stage/d).mkdir()
        shutil.copytree(APP/"assets", stage/"assets", dirs_exist_ok=True)
        shutil.copytree(ASSETS, stage/"assets"/"assets", dirs_exist_ok=True)
        shutil.copytree(APP/"res", stage/"res", dirs_exist_ok=True)
        shutil.copy2(ICON,stage/"assets"/"assets"/"app_icon.png")
        (stage/"res"/"drawable").mkdir(exist_ok=True)
        shutil.copy2(ICON,stage/"res"/"drawable"/"app_icon.png")
        run([BT/"aapt2.exe","compile","--dir",stage/"res","-o",stage/"res.zip"])
        run([BT/"aapt2.exe","link","-o",stage/"base.apk","-I",PLATFORM,
             "--manifest",APP/"AndroidManifest.xml","-A",stage/"assets",stage/"res.zip"])
        run([JAVAC,"-encoding","UTF-8","-source","8","-target","8","-bootclasspath",PLATFORM,
             "-classpath",PLATFORM,"-d",stage/"classes",*sorted((APP/"java").rglob("*.java"))])
        run([JAVA,"-cp",BT/"lib"/"d8.jar","com.android.tools.r8.D8","--min-api","24",
             "--lib",PLATFORM,"--output",stage/"dex",*sorted((stage/"classes").rglob("*.class"))])
        with zipfile.ZipFile(stage/"base.apk","a",compression=zipfile.ZIP_STORED) as z:
            for f in sorted((stage/"dex").glob("classes*.dex")):
                z.write(f,f.name)
        run([BT/"zipalign.exe","-f","-p","4",stage/"base.apk",stage/"aligned.apk"])
        if release:
            alias = os.environ["ARCHIVE_SIGNING_ALIAS"]
            os.environ.setdefault("ARCHIVE_SIGNING_KEY_PASSWORD",os.environ["ARCHIVE_SIGNING_PASSWORD"])
            sign_args = ["--ks",release,"--ks-key-alias",alias,
                         "--ks-pass","env:ARCHIVE_SIGNING_PASSWORD","--key-pass","env:ARCHIVE_SIGNING_KEY_PASSWORD"]
        else:
            key=OUTPUT/"local-test.keystore"
            if not key.exists():
                run([KEYTOOL,"-genkeypair","-noprompt","-keystore",key,"-storepass","android",
                     "-keypass","android","-alias","todayarchive-test","-keyalg","RSA","-keysize","2048",
                     "-validity","10000","-dname","CN=TodayArchive Test Build,O=Development,C=CN"])
            sign_args=["--ks",key,"--ks-key-alias","todayarchive-test","--ks-pass","pass:android","--key-pass","pass:android"]
        signer=[JAVA,"-jar",BT/"lib"/"apksigner.jar"]
        run([*signer,"sign",*sign_args,"--out",stage/"signed.apk",stage/"aligned.apk"])
        info=run([*signer,"verify","--verbose","--print-certs",stage/"signed.apk"],capture=True)
        assert info is not None
        print(info)
        expected=os.environ.get("ARCHIVE_EXPECTED_CERT_SHA256")
        if expected:
            actual = next((v.split(": ",1)[1].strip() for v in info.splitlines()
                           if v.startswith("Signer #1 certificate SHA-256 digest: ")), "")
            if actual != expected:
                raise SystemExit("Signing certificate does not match the pinned release certificate.")
        run([BT/"zipalign.exe","-c","-p","4",stage/"signed.apk"])
        shutil.copy2(stage/"signed.apk",out)
        sha=hashlib.sha256(out.read_bytes()).hexdigest()
        pathlib.Path(str(out)+".sha256").write_text(f"{sha}  {out.name}\n",encoding="ascii")
        print("APK:",out)
        print("SHA256:",sha)

if __name__ == "__main__":
    main()
