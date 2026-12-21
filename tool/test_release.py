import hashlib
import json
import os
import tempfile
import unittest
from pathlib import Path
from unittest.mock import Mock, patch

import release as r


class ReleaseTest(unittest.TestCase):
    def test_versions(self):
        for mode, expected in [
            ("patch", "1.0.6"),
            ("minor", "1.1.0"),
            ("build", "1.0.5"),
        ]:
            self.assertEqual(
                r.next_version("version: 1.0.5+19", mode)[:2], (expected, "20")
            )

    def test_internal_only(self):
        with (
            tempfile.TemporaryDirectory() as tmp,
            patch.object(r, "KEYS", Path(tmp)),
            patch.object(r, "Credentials"),
            patch.object(r, "AuthorizedSession"),
            patch.object(r, "api") as api,
        ):
            key = Path(tmp) / "yellowtown-play.json"
            key.touch(mode=0o600)
            bundle = Path(tmp) / "sample.aab"
            bundle.write_bytes(b"sample")
            api.side_effect = [
                {"id": "123"},
                {"tracks": [{"track": "internal"}]},
                {"versionCode": 20, "sha256": hashlib.sha256(b"sample").hexdigest()},
                {},
                {},
                {},
            ]
            r.play("20", bundle)
            self.assertEqual(
                api.call_args_list[3].args[2], r.EDITS + "/123/tracks/internal"
            )
            self.assertEqual(
                api.call_args_list[3].kwargs["json"]["releases"][0]["versionCodes"],
                ["20"],
            )
            self.assertTrue(
                api.call_args_list[-1].args[2].endswith("ERROR_IF_IN_REVIEW")
            )
            api.reset_mock()
            api.side_effect = [
                {"id": "123"},
                {"tracks": [{"track": "internal"}]},
                RuntimeError("upload failed"),
                {},
            ]
            with self.assertRaises(RuntimeError):
                r.play("20", bundle)
            self.assertEqual(api.call_args.args[1], "DELETE")
            self.assertFalse(any(c.args[1] == "PUT" for c in api.call_args_list))

    def test_external_change_reopens_edit_and_checks_track(self):
        with (
            tempfile.TemporaryDirectory() as tmp,
            patch.object(r, "KEYS", Path(tmp)),
            patch.object(r, "Credentials"),
            patch.object(r, "AuthorizedSession") as auth,
            patch.object(r.time, "sleep"),
        ):
            (Path(tmp) / "yellowtown-play.json").touch(mode=0o600)
            bundle = Path(tmp) / "release.aab"
            bundle.write_bytes(b"sample")

            def response(data, status=200):
                res = Mock(ok=status == 200, status_code=status)
                res.json.return_value = data
                return res

            request = auth.return_value.__enter__.return_value.request
            conflict = response(
                {
                    "error": {
                        "message": "A change was made to the application outside of this Edit, please create a new edit."
                    }
                },
                400,
            )
            request.side_effect = [
                response({"id": "first"}),
                response({"tracks": [{"track": "internal"}]}),
                response(
                    {"versionCode": 22, "sha256": hashlib.sha256(b"sample").hexdigest()}
                ),
                response({}),
                response({}),
                conflict,
                response({}),
                response({"id": "second"}),
                response(
                    {
                        "tracks": [
                            {
                                "track": "internal",
                                "releases": [
                                    {"versionCodes": ["23"], "status": "completed"}
                                ],
                            }
                        ]
                    }
                ),
                response({}),
            ]
            with self.assertRaisesRegex(RuntimeError, "빌드 번호"):
                r.play("22", bundle)
            self.assertTrue(
                request.call_args_list[8].args[1].endswith("/second/tracks")
            )
            self.assertEqual(sum(c.args[0] == "PUT" for c in request.call_args_list), 1)

    def test_retry_is_bounded_and_specific(self):
        with patch.object(r, "_play_edit") as edit, patch.object(r.time, "sleep"):
            edit.side_effect = r.PlayEditConflict("stale")
            with self.assertRaises(r.PlayEditConflict):
                r.play("22")
            self.assertEqual(edit.call_count, 3)
            edit.reset_mock()
            edit.side_effect = RuntimeError("in review")
            with self.assertRaisesRegex(RuntimeError, "in review"):
                r.play("22")
            self.assertEqual(edit.call_count, 1)

    def test_recover_committed_play_upload(self):
        with (
            tempfile.TemporaryDirectory() as tmp,
            patch.object(r, "KEYS", Path(tmp)),
            patch.object(r, "Credentials"),
            patch.object(r, "AuthorizedSession"),
            patch.object(r, "api") as api,
        ):
            (Path(tmp) / "yellowtown-play.json").touch(mode=0o600)
            bundle = Path(tmp) / "release.aab"
            bundle.write_bytes(b"release")
            internal = {
                "track": "internal",
                "releases": [{"versionCodes": ["20"], "status": "completed"}],
            }
            existing = {
                "versionCode": 20,
                "sha256": hashlib.sha256(b"release").hexdigest(),
            }
            for payload in [b"release", b"changed"]:
                api.reset_mock()
                api.side_effect = [
                    {"id": "123"},
                    {"tracks": [internal]},
                    {"bundles": [existing]},
                    {},
                ]
                bundle.write_bytes(payload)
                if payload == b"release":
                    r.play("20", bundle)
                else:
                    with self.assertRaises(RuntimeError):
                        r.play("20", bundle)
                self.assertEqual(
                    [c.args[1] for c in api.call_args_list],
                    ["POST", "GET", "GET", "DELETE"],
                )

    def test_retry_apple_then_push(self):
        cwd = Path.cwd()
        with (
            tempfile.TemporaryDirectory() as tmp,
            patch.object(r, "git") as git,
            patch.object(r, "play") as play,
            patch.object(r, "build") as build,
            patch.object(r, "notify"),
            patch.object(r, "run") as run,
            patch.object(r, "KEYS", Path(tmp)),
            patch.object(r, "FLUTTER", __file__),
            patch.object(r, "JDK", Path(tmp)),
        ):
            os.chdir(tmp)
            try:
                Path("bin").mkdir()
                Path("bin/keytool").touch()
                Path("yellowtown-key.properties").touch()
                r.PUB.write_text("version: 1.0.5+19")
                state = Path("progress.json")
                head = "old"

                def fake_git(*args):
                    nonlocal head
                    if args[0] == "commit":
                        head = "new"
                    if args[0] == "push" and not Path("retried").exists():
                        Path("retried").touch()
                        raise RuntimeError("push failed")
                    return {
                        "rev-parse": str(state) if args[-1] != "HEAD" else head,
                        "branch": "main",
                        "remote": "https://github.com/muggle-lab/yellowtown-client.git",
                        "ls-remote": head,
                    }.get(args[0], "")

                git.side_effect = fake_git

                def fake_build(name, code, out):
                    aab = out / f"yellowtown-{name}-{code}.aab"
                    aab.write_bytes(b"test")
                    binary = (
                        out
                        / "YellowTown.xcarchive/Products/Applications/Runner.app/Frameworks/App.framework/App"
                    )
                    binary.parent.mkdir(parents=True)
                    binary.write_bytes(b"ios")
                    return aab, out / "YellowTown.xcarchive"

                build.side_effect = fake_build
                run.side_effect = [RuntimeError("apple failed"), None]
                with (
                    patch("sys.argv", ["release"]),
                    self.assertRaisesRegex(RuntimeError, "apple failed"),
                ):
                    r.main()
                self.assertEqual(json.loads(state.read_text())["stage"], "apple")
                with patch("sys.argv", ["release", "--resume"]):
                    with self.assertRaisesRegex(RuntimeError, "push failed"):
                        r.main()
                    r.main()
                self.assertEqual(play.call_count, 2)
                self.assertEqual(run.call_count, 2)
                self.assertFalse(state.exists())
                self.assertEqual(r.PUB.read_text(), "version: 1.0.6+20")
            finally:
                os.chdir(cwd)


if __name__ == "__main__":
    unittest.main()
