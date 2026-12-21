"""YellowTown macOS release. Only Google's internal track may be written."""

import argparse
import contextlib
import fcntl
import hashlib
import json
import os
import plistlib
import re
import shutil
import subprocess
import sys
import time
import zipfile
from pathlib import Path

import requests
from google.auth.transport.requests import AuthorizedSession
from google.oauth2.service_account import Credentials

KEYS = Path.home() / "keys"
PUB = Path("pubspec.yaml")
APP = "com.mugglelab.yellowtown"
TEAM = "U47R7R8G22"
FLUTTER = os.getenv("YT_FLUTTER", str(Path.home() / "fvm/versions/3.44.0/bin/flutter"))
JDK = Path(
    os.getenv(
        "JAVA_HOME", "/Applications/Android Studio.app/Contents/jbr/Contents/Home"
    )
)
API = "https://androidpublisher.googleapis.com"
EDITS = "/androidpublisher/v3/applications/" + APP + "/edits"
OPTIONS = Path("tool/AppStoreUpload.plist").resolve()
SIGNER = "341f4dae7d45903601059a254a7c725a9a11a33ec19390ceacc445cf30b822f1"


def require(condition, message):
    if not condition:
        raise RuntimeError(message)


def run(*args, capture=False):
    result = subprocess.run(
        args, check=True, text=True, stdout=subprocess.PIPE if capture else None
    )
    return result.stdout.strip() if capture else None


def git(*args):
    return run("git", *args, capture=True)


def next_version(text, mode):
    match = re.search(r"^version: (\d+)\.(\d+)\.(\d+)\+(\d+)$", text, re.MULTILINE)
    require(match, "pubspec.yaml 버전 형식을 확인하세요.")
    major, minor, patch, number = map(int, match.groups())
    if mode == "minor":
        minor, patch = minor + 1, 0
    elif mode == "patch":
        patch += 1
    name = f"{major}.{minor}.{patch}"
    code = str(number + 1)
    return (
        name,
        code,
        text[: match.start()] + f"version: {name}+{code}" + text[match.end() :],
    )


class PlayEditConflict(RuntimeError):
    """Google explicitly invalidated this edit after an external app change."""


def api(session, method, path, **kwargs):
    res = session.request(method, API + path, timeout=(15, 300), **kwargs)
    if not res.ok:
        message = res.json()["error"]["message"][:400]
        if res.status_code == 400 and "outside of this edit" in message.lower():
            raise PlayEditConflict(message)
        raise RuntimeError(f"Play {res.status_code} {message}")
    return res.json() if res.content else {}


def play(code, bundle=None):
    for attempt in range(3):
        try:
            return _play_edit(code, bundle)
        except PlayEditConflict:
            if attempt == 2:
                raise
            print("Play 앱 변경 감지. 새 편집에서 트랙을 다시 확인합니다.", flush=True)
            time.sleep(2 ** (attempt + 1))


def _play_edit(code, bundle):
    key = KEYS / "yellowtown-play.json"
    require(
        key.is_file() and not key.stat().st_mode & 0o077,
        f"{key} 파일 및 권한 600 확인 필요",
    )
    creds = Credentials.from_service_account_file(
        str(key), scopes=["https://www.googleapis.com/auth/androidpublisher"]
    )
    with AuthorizedSession(creds) as session:
        edit = EDITS + "/" + api(session, "POST", EDITS, json={})["id"]
        committed = False
        try:
            tracks = api(session, "GET", edit + "/tracks")["tracks"]
            internal = next(t for t in tracks if t["track"] == "internal")
            releases = internal.get("releases", [])
            print("Play 내부 테스트 연결 확인", flush=True)
            if bundle is not None and any(
                code in rel.get("versionCodes", []) and rel["status"] == "completed"
                for rel in releases
            ):
                bundles = api(session, "GET", edit + "/bundles")["bundles"]
                digest = hashlib.sha256(bundle.read_bytes()).hexdigest()
                require(
                    any(
                        str(b["versionCode"]) == code and b["sha256"].lower() == digest
                        for b in bundles
                    ),
                    "동일한 Play 빌드 번호의 다른 파일이 있습니다.",
                )
                print("이미 내부 테스트에 등록된 동일한 AAB입니다.")
                return
            used = [
                int(c)
                for t in tracks
                for r in t.get("releases", [])
                for c in (r.get("versionCodes") or [])
            ]
            require(
                int(code) > max(used, default=0),
                "Play에 같거나 더 높은 빌드 번호가 있습니다.",
            )
            if bundle is None:
                return
            require(
                all(r["status"] == "completed" for r in releases),
                "기존 내부 테스트 초안을 먼저 확인하세요.",
            )
            with bundle.open("rb") as body:
                uploaded = api(
                    session,
                    "POST",
                    "/upload" + edit + "/bundles?uploadType=media",
                    data=body,
                    headers={"Content-Type": "application/octet-stream"},
                )
            require(str(uploaded["versionCode"]) == code, "Play 빌드 번호 불일치")
            require(
                uploaded["sha256"].lower()
                == hashlib.sha256(bundle.read_bytes()).hexdigest(),
                "AAB 해시 불일치",
            )
            api(
                session,
                "PUT",
                edit + "/tracks/internal",
                json={
                    "track": "internal",
                    "releases": [{"versionCodes": [code], "status": "completed"}],
                },
            )
            api(session, "POST", edit + ":validate")
            api(
                session,
                "POST",
                edit + ":commit?changesInReviewBehavior=ERROR_IF_IN_REVIEW",
            )
            committed = True
            print("Google Play 내부 테스트 업로드 완료", flush=True)
        finally:
            if not committed:
                try:
                    api(session, "DELETE", edit)
                except (RuntimeError, requests.RequestException, ValueError):
                    print("Play 임시 편집 정리 상태를 확인하세요.", file=sys.stderr)


@contextlib.contextmanager
def signing():
    path = Path("android/key.properties")
    created = not path.exists()
    if created:
        path.symlink_to(KEYS / "yellowtown-key.properties")
    try:
        require(path.is_file(), "Android 업로드 서명 설정이 없습니다.")
        yield
    finally:
        if (
            created
            and path.is_symlink()
            and path.readlink() == KEYS / "yellowtown-key.properties"
        ):
            path.unlink()


def verify_bundle(bundle, name, code):
    cert = run(
        JDK / "bin/keytool",
        "-J-Duser.language=en",
        "-printcert",
        "-jarfile",
        bundle,
        capture=True,
    )
    require(
        SIGNER in cert.lower().replace(":", ""), "기존 업로드 키와 다른 서명입니다."
    )
    run(JDK / "bin/jarsigner", "-verify", bundle, capture=True)
    with zipfile.ZipFile(bundle) as z:
        manifest = z.read("base/manifest/AndroidManifest.xml")
        # AAPT2 XmlAttribute stores the raw value as protobuf field 3.
        for attr, value in [
            ("versionName", name),
            ("versionCode", code),
            ("package", APP),
        ]:
            require(
                attr.encode() + bytes([26, len(value)]) + value.encode() in manifest,
                "AAB 불일치 " + attr,
            )


def build(name, code, out):
    flags = [
        "--release",
        "--dart-define=APP_ENV=prod",
        "--build-name=" + name,
        "--build-number=" + code,
    ]
    run(FLUTTER, "pub", "get", "--enforce-lockfile")
    run(FLUTTER, "analyze", "--no-pub", "--no-fatal-infos", "lib", "test")
    run(FLUTTER, "test", "--no-pub", "--reporter", "expanded")
    with signing():
        run(FLUTTER, "build", "appbundle", *flags)
    bundle = out / f"yellowtown-{name}-{code}.aab"
    shutil.copyfile("build/app/outputs/bundle/release/app-release.aab", bundle)
    verify_bundle(bundle, name, code)
    run(FLUTTER, "build", "ios", "--config-only", "--no-codesign", *flags)
    archive = out / "YellowTown.xcarchive"
    run(
        "xcodebuild",
        "-quiet",
        "-workspace",
        "ios/Runner.xcworkspace",
        "-scheme",
        "Runner",
        "-configuration",
        "Release",
        "-destination",
        "generic/platform=iOS",
        "-archivePath",
        archive,
        "DEVELOPMENT_TEAM=" + TEAM,
        "-allowProvisioningUpdates",
        "archive",
    )
    info = plistlib.loads((archive / "Info.plist").read_bytes())[
        "ApplicationProperties"
    ]
    require(
        (
            info["CFBundleIdentifier"],
            info["CFBundleShortVersionString"],
            info["CFBundleVersion"],
            info["Team"],
        )
        == (APP, name, code, TEAM),
        "iOS 앱 식별자, 팀 또는 버전 불일치",
    )
    return bundle, archive


def notify(message):
    print(message, flush=True)
    hook = KEYS / "yellowtown-release-slack.url"
    if not hook.exists():
        return
    try:
        url = hook.read_text().strip()
        require(
            url.startswith("https://hooks.slack.com/services/"), "Slack URL 확인 필요"
        )
        response = requests.post(
            url, json={"text": message}, timeout=10, allow_redirects=False
        )
        require(
            response.status_code == 200 and response.text.strip() == "ok",
            "Slack 전송 실패",
        )
    except (OSError, RuntimeError, ValueError):
        print("Slack 알림 전송 실패. 로컬 결과를 확인하세요.", file=sys.stderr)


def main():
    parser = argparse.ArgumentParser(
        description="노란동네 App Store Connect 및 Play 내부 테스트 배포"
    )
    parser.add_argument(
        "mode", choices=["patch", "minor", "build"], nargs="?", default="patch"
    )
    modes = parser.add_mutually_exclusive_group()
    modes.add_argument(
        "--check", action="store_true", help="Play 연결 및 로컬 설정 확인"
    )
    modes.add_argument(
        "--build-only", action="store_true", help="테스트 및 서명 빌드만 수행"
    )
    modes.add_argument("--resume", action="store_true", help="중단된 업로드 재개")
    args = parser.parse_args()
    state = Path(git("rev-parse", "--git-path", "yellowtown-release.json"))
    with state.with_suffix(".lock").open("a") as lock:
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError as error:
            raise RuntimeError("다른 배포 작업이 실행 중입니다.") from error
        execute(args, state)


def execute(args, state):
    head = git("rev-parse", "HEAD")
    name, code, updated = next_version(PUB.read_text(), args.mode)
    tag = f"{name}+{code}"
    if not args.resume:
        print("노란동네", tag, flush=True)
    require(
        Path(FLUTTER).is_file() and (JDK / "bin/keytool").is_file(),
        "Flutter/JDK 위치 확인 필요",
    )
    require(
        (KEYS / "yellowtown-key.properties").exists()
        or Path("android/key.properties").exists(),
        "Android 서명 키 설정 필요",
    )
    opts = plistlib.loads(OPTIONS.read_bytes())
    require(
        opts["destination"] == "upload"
        and opts["teamID"] == TEAM
        and not opts["manageAppVersionAndBuildNumber"],
        "iOS 업로드 설정 확인 필요",
    )
    if args.check:
        play(code)
        print(
            "Slack",
            "설정됨" if (KEYS / "yellowtown-release-slack.url").exists() else "미설정",
        )
        return
    out = Path(
        "build/releases", ("preview-" if args.build_only else "") + tag
    ).resolve()
    out.mkdir(parents=True, exist_ok=True)
    if args.build_only:
        build(name, code, out)
        print("빌드 검증 완료", out)
        return
    require(git("branch", "--show-current") == "main", "main에서 실행하세요.")
    require(not git("status", "--porcelain"), "배포 전에 모든 변경을 커밋하세요.")
    require(
        git("remote", "get-url", "--push", "origin")
        in (
            "https://github.com/muggle-lab/yellowtown-client.git",
            "git@github.com:muggle-lab/yellowtown-client.git",
        ),
        "origin 주소 확인 필요",
    )
    require(
        state.exists() == args.resume,
        "진행 중인 배포가 있으면 같은 모드에 --resume을 사용하세요.",
    )
    progress = {"head": head, "tag": tag, "stage": "build"}
    if args.resume:
        progress = json.loads(state.read_text())
        require(
            progress["head"] == head
            and (progress["stage"] == "push" or progress["tag"] == tag),
            "기존 배포와 커밋 또는 버전이 다릅니다.",
        )
        tag = progress["tag"]
        print("노란동네 재개", tag, progress["stage"], flush=True)

    def save(stage):
        progress["stage"] = stage
        temp = state.with_suffix(".tmp")
        temp.write_text(json.dumps(progress))
        temp.replace(state)

    try:
        git("fetch", "origin", "main")
        git("merge-base", "--is-ancestor", "origin/main", head)
        if progress["stage"] == "build":
            play(code)
            bundle, _ = build(name, code, out)
            require(
                not git("status", "--porcelain") and git("rev-parse", "HEAD") == head,
                "빌드 중 변경 감지",
            )
            progress["bundle"] = hashlib.sha256(bundle.read_bytes()).hexdigest()
            progress["ios"] = hashlib.sha256(
                (
                    out
                    / "YellowTown.xcarchive/Products/Applications/Runner.app/Frameworks/App.framework/App"
                ).read_bytes()
            ).hexdigest()
            save("play")
        if progress["stage"] == "play":
            bundle = out / f"yellowtown-{name}-{code}.aab"
            require(
                hashlib.sha256(bundle.read_bytes()).hexdigest() == progress["bundle"],
                "AAB 변경 감지",
            )
            play(code, bundle)
            save("apple")
        if progress["stage"] == "apple":
            binary = (
                out
                / "YellowTown.xcarchive/Products/Applications/Runner.app/Frameworks/App.framework/App"
            )
            require(
                hashlib.sha256(binary.read_bytes()).hexdigest() == progress["ios"],
                "iOS 아카이브 변경 감지",
            )
            run(
                "xcodebuild",
                "-exportArchive",
                "-archivePath",
                out / "YellowTown.xcarchive",
                "-exportOptionsPlist",
                OPTIONS,
                "-exportPath",
                out / "upload",
                "-allowProvisioningUpdates",
            )
            save("git")
        if progress["stage"] == "git":
            require(
                not git("status", "--porcelain") and git("rev-parse", "HEAD") == head,
                "업로드 중 변경 감지",
            )
            old = PUB.read_text()
            PUB.write_text(updated)
            try:
                git("commit", "-m", f"노란동네 {tag} 배포", "--", "pubspec.yaml")
            except Exception:
                if PUB.read_text() == updated:
                    PUB.write_text(old)
                raise
            progress["head"] = git("rev-parse", "HEAD")
            save("push")
        git("push", "origin", progress["head"] + ":refs/heads/main")
        require(
            git("ls-remote", "origin", "refs/heads/main").split()[0]
            == progress["head"],
            "원격 커밋 확인 실패",
        )
        state.unlink()
        notify(
            f"노란동네 {tag} · Play 내부 테스트 및 App Store Connect 업로드 완료 · main {progress['head'][:8]}"
        )
    except Exception:
        notify(f"노란동네 {tag} · {progress['stage']} 단계에서 중단")
        raise


if __name__ == "__main__":
    main()
