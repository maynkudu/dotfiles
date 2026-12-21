import importlib.machinery
import importlib.util
import io
from http.client import IncompleteRead
import json
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch


SCRIPT = Path(__file__).resolve().parents[1] / "bin" / "codex-check"
LOADER = importlib.machinery.SourceFileLoader("codex_check", str(SCRIPT))
SPEC = importlib.util.spec_from_loader(LOADER.name, LOADER)
codex_check = importlib.util.module_from_spec(SPEC)
sys.modules[LOADER.name] = codex_check
LOADER.exec_module(codex_check)


class FakeResponse:
    def __init__(self, payload, status=200, stream=False):
        self.status = status
        self.headers = {"Content-Type": "text/event-stream" if stream else "application/json"}
        self.payload = io.BytesIO(payload.encode() if stream else json.dumps(payload).encode())

    def __enter__(self):
        return self

    def __exit__(self, *_args):
        return None

    def read(self, *args):
        return self.payload.read(*args)

    def __iter__(self):
        return iter(self.payload)

    def getcode(self):
        return self.status


def sse(*events):
    return "".join("data: " + json.dumps(event) + "\n\n" for event in events)


def api_provider(wire_api="responses"):
    return codex_check.Provider(
        profile="router", name="Gateway", base_url="https://router.example/v1",
        wire_api=wire_api, env_key=None, static_token="never-print-this-key",
        headers=(("x-openai-actor-authorization", "private-actor-value"),),
        model_ids=("gpt-one",), aliases=("router",), is_default=True,
    )


class CodexCheckTests(unittest.TestCase):
    def test_discovers_api_profiles_and_skips_profiles_without_api_keys(self):
        with tempfile.TemporaryDirectory() as tmp:
            home = Path(tmp)
            oauth = home / ".codex-oauth"
            oauth.mkdir()
            (oauth / "config.toml").write_text(
                'model_provider="OpenAI"\n'
                '[model_providers.OpenAI]\nbase_url="https://api.example/v1"\n'
            )
            profile = home / ".codex-xingchi"
            profile.mkdir()
            (profile / "config.toml").write_text(
                'model="gpt-example"\nmodel_provider="Gateway"\n'
                '[model_providers.Gateway]\nbase_url="https://api.xingchi.example/v1"\n'
                'env_key="XINGCHI_KEY"\nwire_api="responses"\n'
                '[model_providers.Backup]\nbase_url="https://backup.xingchi.example/v1"\n'
                'env_key="BACKUP_KEY"\nwire_api="responses"\n'
            )
            (profile / "models.json").write_text(json.dumps({"models": [{"slug": "gpt-example"}]}))

            providers = codex_check.discover_providers(home)

        self.assertEqual({provider.name for provider in providers}, {"Backup", "Gateway"})
        default_provider = next(provider for provider in providers if provider.is_default)
        self.assertEqual(default_provider.profile, "xingchi")
        self.assertEqual(default_provider.model_ids, ("gpt-example",))
        self.assertEqual(next(provider for provider in providers if not provider.is_default).model_ids, ())
        self.assertTrue(default_provider.matches("xingchi"))
        self.assertTrue(default_provider.matches("api.xingchi.example"))

    def test_aval_reads_model_ids_from_openai_compatible_response(self):
        provider = codex_check.Provider(
            profile="router", name="Gateway", base_url="https://router.example/v1",
            wire_api="responses", env_key=None, static_token="sample-key",
            aliases=("router", "router.example"),
        )
        with patch.object(codex_check, "urlopen", return_value=FakeResponse({
            "data": [{"id": "gpt-one"}, {"id": "gpt-two"}, {"name": "missing-id"}]
        })) as mocked:
            result, models = codex_check.fetch_available_models(provider)

        self.assertTrue(result.ok)
        self.assertEqual(models, ["gpt-one", "gpt-two"])
        request = mocked.call_args.args[0]
        self.assertEqual(request.full_url, "https://router.example/v1/models")
        self.assertEqual(request.get_header("Authorization"), "Bearer sample-key")

    def test_probe_sends_responses_api_prompt_without_printing_the_key(self):
        provider = codex_check.Provider(
            profile="router", name="Gateway", base_url="https://router.example/v1",
            wire_api="responses", env_key=None, static_token="never-print-this-key",
            aliases=("router",),
        )
        with patch.object(codex_check, "urlopen", return_value=FakeResponse({
            "id": "response-1", "status": "completed",
            "output": [{"type": "message", "content": [{"type": "output_text", "text": "hi"}]}],
        })) as mocked:
            result = codex_check.probe_model(provider, "gpt-one", "hi")

        request = mocked.call_args.args[0]
        self.assertTrue(result.ok)
        self.assertEqual(request.full_url, "https://router.example/v1/responses")
        self.assertEqual(request.method, "POST")
        self.assertEqual(json.loads(request.data), {
            "model": "gpt-one",
            "input": [{"role": "user", "content": [{"type": "input_text", "text": "hi"}]}],
            "stream": True, "store": False,
        })
        self.assertNotIn("never-print-this-key", repr(provider))
        self.assertNotIn("never-print-this-key", str(result))

    def test_probe_supports_chat_completions(self):
        provider = codex_check.Provider(
            profile="router", name="Gateway", base_url="https://router.example/v1",
            wire_api="chat", env_key=None, static_token="sample-key",
            aliases=("router",),
        )
        with patch.object(codex_check, "urlopen", return_value=FakeResponse({
            "choices": [{"message": {"content": "hi"}, "finish_reason": "stop"}]
        })) as mocked:
            result = codex_check.probe_model(provider, "gpt-one", "hi")

        self.assertTrue(result.ok)
        request = mocked.call_args.args[0]
        self.assertEqual(request.full_url, "https://router.example/v1/chat/completions")
        self.assertTrue(json.loads(request.data)["stream"])

    def test_http_failure_does_not_include_credentials_in_result(self):
        provider = codex_check.Provider(
            profile="router", name="Gateway", base_url="https://router.example/v1",
            wire_api="responses", env_key=None, static_token="never-print-this-key",
            aliases=("router",),
        )
        from urllib.error import HTTPError

        with patch.object(codex_check, "urlopen", side_effect=HTTPError(
            "https://router.example/v1/responses", 401, "Unauthorized", {}, None
        )):
            result = codex_check.probe_model(provider, "gpt-one", "hi")

        self.assertFalse(result.ok)
        self.assertEqual(result.status, 401)
        self.assertNotIn("never-print-this-key", str(result))

    def test_aval_reports_missing_api_key_source_as_a_failed_check(self):
        provider = codex_check.Provider(
            profile="router", name="Gateway", base_url="https://router.example/v1",
            wire_api="responses", env_key=None,
        )

        result, models = codex_check.fetch_available_models(provider)

        self.assertFalse(result.ok)
        self.assertIn("no usable API key source", result.error)
        self.assertEqual(models, [])

    def test_argument_defaults_and_positional_values(self):
        args = codex_check.parse_args([])
        self.assertEqual(args.prompt, "hi")
        self.assertIsNone(args.model)
        self.assertIsNone(args.provider)

        args = codex_check.parse_args(["gpt-one", "router", "say hi"])
        self.assertEqual((args.model, args.provider, args.prompt), ("gpt-one", "router", "say hi"))

        args = codex_check.parse_args(["aval", "router"])
        self.assertEqual((args.command, args.provider), ("aval", "router"))

    def test_reads_explicit_catalog_and_includes_current_model_when_cache_is_stale(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / "custom.json").write_text(json.dumps({"models": [{"slug": "cached-model"}]}))
            models = codex_check.model_ids_for(root, {
                "model_catalog_json": "custom.json", "model": "current-model", "review_model": "cached-model",
            })
        self.assertEqual(models, ("cached-model", "current-model"))

    def test_stream_requires_completed_event_and_text(self):
        events = sse(
            {"type": "response.created", "response": {"id": "r1", "status": "in_progress"}},
            {"type": "response.output_text.delta", "delta": "Hi"},
            {"type": "response.completed", "response": {"status": "completed"}},
        )
        with patch.object(codex_check, "urlopen", return_value=FakeResponse(events, stream=True)) as mocked:
            result = codex_check.probe_model(api_provider(), "gpt-one", "hi", timeout=75)
        self.assertTrue(result.ok, result.error)
        self.assertEqual(mocked.call_args.kwargs["timeout"], 75)
        self.assertEqual(mocked.call_args.args[0].get_header("Accept"), "text/event-stream")

    def test_stream_false_success_cases(self):
        cases = [
            (sse({"type": "response.created", "response": {"id": "r1"}}), "without a completed"),
            (sse({"type": "response.output_text.delta", "delta": "partial"}) + "data: [DONE]\n\n", "without a completed"),
            (sse({"type": "response.completed", "response": {"status": "completed", "output": []}}), "no text"),
            (sse({"type": "response.incomplete", "response": {"incomplete_details": {"reason": "max_output_tokens"}}}), "max_output_tokens"),
            (sse({"type": "response.failed", "response": {"error": {"message": "upstream failed"}}}), "upstream failed"),
            (sse({"type": "error", "code": "quota", "message": "insufficient balance"}), "quota: insufficient balance"),
        ]
        for events, expected in cases:
            with self.subTest(expected=expected), patch.object(
                codex_check, "urlopen", return_value=FakeResponse(events, stream=True)
            ):
                result = codex_check.probe_model(api_provider(), "gpt-one", "hi")
                self.assertFalse(result.ok)
                self.assertEqual(result.status, 200)
                self.assertIn(expected, result.error)

    def test_json_ids_and_empty_lists_are_not_success(self):
        for payload in ({"id": "r1"}, {"output": []}, {"status": "failed", "output_text": "partial"}):
            with self.subTest(payload=payload), patch.object(codex_check, "urlopen", return_value=FakeResponse(payload)):
                self.assertFalse(codex_check.probe_model(api_provider(), "gpt-one", "hi").ok)

    def test_stream_can_use_text_in_final_event_and_multiline_data(self):
        events = ': keepalive\r\nevent: response.completed\r\ndata: {"type":"response.completed",\r\ndata: "response":{"status":"completed","output_text":"Hi"}}\r\n\r\n'
        with patch.object(codex_check, "urlopen", return_value=FakeResponse(events, stream=True)):
            self.assertTrue(codex_check.probe_model(api_provider(), "gpt-one", "hi").ok)

    def test_chat_stream_requires_text_and_finish_reason(self):
        for finish, expected in (("stop", True), ("length", False), (None, False)):
            events = sse({"choices": [{"delta": {"content": "Hi"}, "finish_reason": finish}]})
            with self.subTest(finish=finish), patch.object(codex_check, "urlopen", return_value=FakeResponse(events, stream=True)):
                result = codex_check.probe_model(api_provider("chat"), "gpt-one", "hi")
                self.assertEqual(result.ok, expected)

    def test_provider_error_details_are_visible_and_redacted_for_both_commands(self):
        from urllib.error import HTTPError
        payload = {"error": {"code": "stream_required", "message": "use stream=true never-print-this-key private-actor-value\n"}}
        for probe in (
            lambda: codex_check.probe_model(api_provider(), "gpt-one", "hi"),
            lambda: codex_check.fetch_available_models(api_provider())[0],
        ):
            error = HTTPError("https://router.example/v1/responses", 400, "Bad Request", {}, io.BytesIO(json.dumps(payload).encode()))
            with patch.object(codex_check, "urlopen", side_effect=error):
                result = probe()
            self.assertIn("stream_required: use stream=true", result.error)
            self.assertNotIn("never-print-this-key", result.error)
            self.assertNotIn("private-actor-value", result.error)
            self.assertNotIn("\n", result.error)

    def test_timeout_is_configurable_and_explained(self):
        self.assertEqual(codex_check.parse_args(["--timeout", "120"]).timeout, 120)
        self.assertEqual(codex_check.parse_args(["aval", "--timeout", "45"]).timeout, 45)
        with patch.object(codex_check, "urlopen", side_effect=TimeoutError()):
            result = codex_check.probe_model(api_provider(), "gpt-one", "hi", timeout=60)
        self.assertIn("timed out after 60s", result.error)

    def test_interrupted_http_stream_is_a_failure_instead_of_a_crash(self):
        response = FakeResponse("", stream=True)
        with patch.object(FakeResponse, "__iter__", side_effect=IncompleteRead(b"")), patch.object(
            codex_check, "urlopen", return_value=response
        ):
            result = codex_check.probe_model(api_provider(), "gpt-one", "hi")
        self.assertFalse(result.ok)
        self.assertEqual(result.status, 200)
        self.assertEqual(result.error, "IncompleteRead")


    def picker(self):
        provider = codex_check.Provider(
            profile="router", name="Gateway", base_url="https://router.example/v1", wire_api="responses",
            env_key=None, static_token="sample-key", model_ids=("gpt-one", "gpt-two", "other"),
            is_default=True, default_model="gpt-one",
        )
        picker = codex_check.Picker([provider], "hi", 5)
        self.addCleanup(picker.pool.shutdown)
        return picker

    def test_picker_selects_defaults_and_never_checks_models_hidden_by_search(self):
        picker = self.picker()
        self.assertEqual([m.name for m in picker.chosen], ["gpt-one"])
        for key in ("/", *"two", "\r"):
            picker.press(key)
        with patch.object(picker, "start") as start:
            picker.render()
            picker.press("down")
            picker.press("\r")
        self.assertEqual([m.name for m in start.call_args.args[0]], ["gpt-two"])

    def test_picker_escape_stops_models_that_were_not_sent(self):
        picker = self.picker()
        first, second, third = picker.models
        first.state, second.state, third.state = "waiting", "waiting", "waiting"

        def probe(*_args):
            picker.press("\x1b")
            return codex_check.CheckResult(True, 200, 0.1)

        with patch.object(codex_check, "probe_model", side_effect=probe) as sent:
            codex_check.check_in_turn(picker.models, "hi", 5)
        self.assertEqual(sent.call_count, 1)
        self.assertEqual([m.state for m in picker.models], ["done", "idle", "idle"])


if __name__ == "__main__":
    unittest.main()
