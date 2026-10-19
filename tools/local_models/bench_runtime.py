"""Authenticated loopback-only access to the shipped llama-server for synthetic benchmarks."""

import contextlib
import json
import os
import re
import secrets
import socket
import subprocess
import threading
import time
import urllib.error
import urllib.request


class LocalServer:
    def __init__(self, helper, model, alias, context, log, embedding=False):
        self.helper, self.model, self.alias = helper, model, alias
        self.context, self.log, self.embedding = context, log, embedding
        self.process, self.samples, self.stop_sampling = None, [], threading.Event()
        self.key = secrets.token_urlsafe(32)
        with socket.socket() as listener:
            listener.bind(("127.0.0.1", 0))
            self.port = listener.getsockname()[1]

    def request(self, endpoint, payload=None, timeout=120):
        request = urllib.request.Request(
            f"http://127.0.0.1:{self.port}/{endpoint}",
            data=None if payload is None else json.dumps(payload).encode(),
            headers={"Authorization": f"Bearer {self.key}", "Content-Type": "application/json"},
        )
        with urllib.request.urlopen(request, timeout=timeout) as response:
            data = response.read(4 * 1024 * 1024 + 1)
            if len(data) > 4 * 1024 * 1024:
                raise ValueError("local response exceeded 4 MiB")
            return json.loads(data)

    def __enter__(self):
        self.started = time.monotonic()
        self.log_handle = self.log.open("xb")
        arguments = [str(self.helper), "--host", "127.0.0.1", "--port", str(self.port),
                     "--model", str(self.model), "--alias", self.alias,
                     "--ctx-size", str(self.context), "--api-key", self.key,
                     "--no-webui", "--log-disable", "--cache-prompt", "-np", "1",
                     "--reasoning", "off", "--reasoning-budget", "0", "-ngl", "99", "-fa", "on"]
        if self.embedding:
            arguments += ["--embedding", "--pooling", "mean"]
        environment = {key: value for key, value in os.environ.items()
                       if not key.startswith(("DYLD_", "HF_", "OPENAI_", "ANTHROPIC_"))}
        self.process = subprocess.Popen(arguments, stdout=self.log_handle,
                                        stderr=self.log_handle, env=environment)
        self.sampler = threading.Thread(target=self._sample, daemon=True)
        self.sampler.start()
        try:
            self._wait_ready()
        except BaseException:
            self.close()
            raise
        self.load_seconds = time.monotonic() - self.started
        return self

    def _wait_ready(self):
        deadline = time.monotonic() + 140
        while time.monotonic() < deadline and self.process.poll() is None:
            try:
                if self.request("health", timeout=2).get("status") == "ok":
                    self.properties = self.request("props", timeout=5)
                    actual = self.properties["default_generation_settings"]["n_ctx"]
                    if not 0 < actual <= self.context:
                        raise ValueError("served context exceeds requested bound")
                    self.context = actual
                    return
            except (urllib.error.URLError, TimeoutError):
                time.sleep(0.2)
        raise RuntimeError(f"local helper did not become ready; exit={self.process.poll()}")

    def _sample(self):
        while not self.stop_sampling.is_set():
            result = subprocess.run(["/usr/bin/footprint", "-p", str(self.process.pid),
                                     "-f", "bytes", "--noCategories"],
                                    capture_output=True, text=True, timeout=5)
            match = re.search(r"phys_footprint:\s+(\d+) B", result.stdout)
            if match:
                self.samples.append({"seconds": round(time.monotonic() - self.started, 3),
                                     "bytes": int(match.group(1))})
            self.stop_sampling.wait(1)

    def token_count(self, messages):
        prompt = self.request("apply-template", {"messages": messages,
                              "chat_template_kwargs": {"enable_thinking": False}})["prompt"]
        return len(self.request("tokenize", {"content": prompt, "add_special": False})["tokens"])

    def close(self):
        self.stop_sampling.set()
        if self.process and self.process.poll() is None:
            self.process.terminate()
            try:
                self.process.wait(timeout=5)
            except subprocess.TimeoutExpired:
                self.process.kill()
                self.process.wait(timeout=5)
        if hasattr(self, "sampler"):
            self.sampler.join(timeout=6)
        if hasattr(self, "log_handle"):
            self.log_handle.close()

    def __exit__(self, *_):
        self.close()


@contextlib.contextmanager
def embedding_server(helper, model, output):
    with LocalServer(helper, model, "nomic-benchmark", 4096, output / "embedding.log", True) as server:
        vector = server.request("v1/embeddings", {"model": "nomic-benchmark", "input": "search_query: Termin"})
        if not vector.get("data", [{}])[0].get("embedding"):
            raise RuntimeError("embedding endpoint returned no vector")
        yield server
