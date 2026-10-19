"""Run at most eight synthetic rewrite cases per model over two bounded context sizes."""

import argparse
import hashlib
import json
import pathlib
import statistics
import subprocess
import time

from bench_corpus import cases, messages, score
from bench_runtime import LocalServer, embedding_server


def verify(path, expected, size):
    if not path.is_file() or path.stat().st_size != size:
        raise ValueError("model size mismatch")
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        while chunk := stream.read(4 * 1024 * 1024):
            digest.update(chunk)
    if digest.hexdigest() != expected:
        raise ValueError("model checksum mismatch")


def sized_messages(server, case):
    if not case.get("target"):
        return messages(case), 0
    per_repeat = max(1, server.token_count(messages(case, 10)) - server.token_count(messages(case))) / 10
    repeats = int((case["target"] - server.token_count(messages(case))) / per_repeat)
    result = messages(case, max(0, repeats))
    return result, repeats


def run_case(server, case):
    prompt, repeats = sized_messages(server, case)
    count = server.token_count(prompt)
    if count + 512 > server.context:
        raise ValueError("prompt plus completion exceeds served context")
    started = time.monotonic()
    response = server.request("v1/chat/completions", {
        "model": server.alias, "messages": prompt, "temperature": 0, "seed": 42,
        "stream": False, "max_tokens": 512, "cache_prompt": True,
        "chat_template_kwargs": {"enable_thinking": False}})
    elapsed = time.monotonic() - started
    output = response["choices"][0]["message"].get("content") or ""
    return dict(id=case["id"], prompt_tokens=count, filler_repeats=repeats,
                seconds=round(elapsed, 4), timings=response.get("timings"),
                usage=response.get("usage"), output=output, **score(case, output))


def run_context(args, context, output):
    receipt = {"requested_context": context, "cases": [], "cold_process_warm_file_cache": True}
    with LocalServer(args.helper, args.model, args.alias, context, output / f"server-{context}.log") as server:
        receipt["load_seconds"] = round(server.load_seconds, 4)
        receipt["served_context"] = server.properties["default_generation_settings"]["n_ctx"]
        receipt["build_info"] = server.properties.get("build_info")
        for index, case in enumerate(cases(context)):
            result = run_case(server, case)
            if index == 0:
                receipt["process_to_first_rewrite_seconds"] = round(time.monotonic() - server.started, 4)
            receipt["cases"].append(result)
            (output / f"context-{context}.json").write_text(json.dumps(receipt, indent=2, ensure_ascii=False) + "\n")
            print(json.dumps({"context": context, "id": result["id"], "seconds": result["seconds"],
                              "passed": result["passed"], "failures": result["failures"]}), flush=True)
        receipt["footprint_samples"] = list(server.samples)
        receipt["peak_footprint_bytes"] = max((x["bytes"] for x in server.samples), default=None)
    return receipt


def main():
    parser = argparse.ArgumentParser()
    for name in ["helper", "model", "embedding", "output"]:
        parser.add_argument("--" + name, required=True, type=pathlib.Path)
    parser.add_argument("--alias", required=True)
    parser.add_argument("--sha256", required=True)
    parser.add_argument("--size", required=True, type=int)
    parser.add_argument("--contexts", nargs="+", type=int, choices=[8192, 16384], default=[8192, 16384])
    args = parser.parse_args()
    if args.output.exists() or len(set(args.contexts)) != len(args.contexts):
        raise ValueError("output must be fresh and contexts unique")
    verify(args.model, args.sha256, args.size)
    verify(args.embedding, "3e24342164b3d94991ba9692fdc0dd08e3fd7362e0aacc396a9a5c54a544c3b7", 146146432)
    args.output.mkdir(parents=True)
    pressure = subprocess.run(["/usr/bin/memory_pressure"], capture_output=True, text=True, timeout=10)
    (args.output / "memory-pressure-before.txt").write_text(pressure.stdout)
    receipts = []
    with embedding_server(args.helper, args.embedding, args.output) as embedding:
        for context in args.contexts:
            receipts.append(run_context(args, context, args.output))
        embedding_peak = max((x["bytes"] for x in embedding.samples), default=None)
    warm = [case["seconds"] for row in receipts for case in row["cases"][1:]]
    summary = dict(alias=args.alias, sha256=args.sha256, bytes=args.size, runtime="b9360",
                   measured_on="Apple M3 Max 48 GiB", contexts=receipts,
                   warm_p50_seconds=statistics.median(warm),
                   warm_p95_seconds=max(warm), warm_p95_method="maximum of six warm samples",
                   embedding_peak_footprint_bytes=embedding_peak,
                   passed=all(case["passed"] for row in receipts for case in row["cases"]))
    (args.output / "result.json").write_text(json.dumps(summary, indent=2, ensure_ascii=False) + "\n")


if __name__ == "__main__":
    main()
