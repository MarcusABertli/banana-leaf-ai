#!/usr/bin/env python3.14
"""
download_model.py
Fetches the exported YOLO26x segmentation ONNX model (model.onnx) from an external
model host (e.g., Hugging Face Hub, GitHub Release, or direct HTTPS URL) into
assets/models/model.onnx so the Flutter app and CI/CD pipeline stay lightweight.

Uses only Python 3.14 standard library modules (zero external dependencies).
"""
import argparse
import hashlib
import os
import shutil
import sys
import urllib.error
import urllib.request
from pathlib import Path

DEFAULT_OUTPUT_PATH = Path("assets/models/model.onnx")
MIN_VALID_MODEL_BYTES = 1 * 1024 * 1024  # 1 MB sanity floor to catch HTML error pages


def build_hf_url(hf_repo: str, hf_file: str, revision: str = "main") -> str:
    clean_repo = hf_repo.strip("/")
    clean_file = hf_file.lstrip("/")
    return f"https://huggingface.co/{clean_repo}/resolve/{revision}/{clean_file}"


def compute_sha256(file_path: Path) -> str:
    digest = hashlib.sha256()
    with file_path.open("rb") as f:
        for chunk in iter(lambda: f.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def download_model(
    url: str,
    output_path: Path = DEFAULT_OUTPUT_PATH,
    expected_sha256: str | None = None,
    auth_token: str | None = None,
    force: bool = False,
) -> Path:
    if output_path.exists() and not force:
        size = output_path.stat().st_size
        if size >= MIN_VALID_MODEL_BYTES:
            print(f"Model already present at {output_path} ({size / (1024 * 1024):.2f} MB). Skipping download.")
            if expected_sha256:
                actual = compute_sha256(output_path)
                if actual.lower() != expected_sha256.lower():
                    raise ValueError(
                        f"Existing model SHA-256 mismatch: expected {expected_sha256}, got {actual}. "
                        "Re-run with --force to re-download."
                    )
                print(f"SHA-256 verified: {actual}")
            return output_path

    if not url:
        raise ValueError(
            "No model download URL provided. Pass --url, --hf-repo, or set MODEL_DOWNLOAD_URL."
        )

    output_path.parent.mkdir(parents=True, exist_ok=True)
    temp_path = output_path.with_suffix(".onnx.part")

    headers = {"User-Agent": "BananaLeafAI-ModelFetcher/1.0"}
    if auth_token:
        headers["Authorization"] = f"Bearer {auth_token}"

    request = urllib.request.Request(url, headers=headers)
    print(f"Downloading ONNX model from: {url}")
    print(f"Target path: {output_path}")

    try:
        with urllib.request.urlopen(request, timeout=300) as response:
            content_type = response.headers.get("Content-Type", "")
            if "text/html" in content_type.lower():
                raise ValueError(
                    f"URL returned HTML ({content_type}) instead of an ONNX binary. "
                    "Ensure you are using a direct download URL (e.g. Hugging Face /resolve/main/...)."
                )

            total_header = response.headers.get("Content-Length")
            total_bytes = int(total_header) if total_header and total_header.isdigit() else None
            downloaded = 0
            next_report_mb = 25

            with temp_path.open("wb") as out_file:
                while True:
                    chunk = response.read(1024 * 1024)
                    if not chunk:
                        break
                    out_file.write(chunk)
                    downloaded += len(chunk)
                    downloaded_mb = downloaded / (1024 * 1024)
                    if downloaded_mb >= next_report_mb:
                        if total_bytes:
                            pct = (downloaded / total_bytes) * 100
                            print(f"  Downloaded {downloaded_mb:.1f} MB ({pct:.1f}%)...")
                        else:
                            print(f"  Downloaded {downloaded_mb:.1f} MB...")
                        next_report_mb += 25
    except urllib.error.HTTPError as exc:
        if temp_path.exists():
            temp_path.unlink()
        raise RuntimeError(f"HTTP error {exc.code} while downloading model: {exc.reason}") from exc
    except Exception:
        if temp_path.exists():
            temp_path.unlink()
        raise

    final_size = temp_path.stat().st_size
    if final_size < MIN_VALID_MODEL_BYTES:
        temp_path.unlink()
        raise ValueError(
            f"Downloaded file is unexpectedly small ({final_size} bytes). "
            "Expected >= 1 MB ONNX model binary."
        )

    if expected_sha256:
        actual = compute_sha256(temp_path)
        if actual.lower() != expected_sha256.lower():
            temp_path.unlink()
            raise ValueError(f"SHA-256 mismatch: expected {expected_sha256}, got {actual}")
        print(f"SHA-256 verified: {actual}")

    shutil.move(str(temp_path), str(output_path))
    print(f"Successfully saved ONNX model to {output_path} ({final_size / (1024 * 1024):.2f} MB)")
    return output_path


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description="Download model.onnx into assets/models/model.onnx for Banana Leaf AI."
    )
    parser.add_argument(
        "--url",
        default=os.environ.get("MODEL_DOWNLOAD_URL", ""),
        help="Direct download URL for model.onnx (defaults to MODEL_DOWNLOAD_URL env var).",
    )
    parser.add_argument(
        "--hf-repo",
        default=os.environ.get("HF_MODEL_REPO", ""),
        help="Optional Hugging Face repo ID (e.g. MarcusABertli/banana-leaf-yolo26x-seg).",
    )
    parser.add_argument(
        "--hf-file",
        default=os.environ.get("HF_MODEL_FILE", "model.onnx"),
        help="File path inside Hugging Face repo (default: model.onnx).",
    )
    parser.add_argument(
        "--hf-revision",
        default=os.environ.get("HF_MODEL_REVISION", "main"),
        help="Hugging Face branch/tag/commit (default: main).",
    )
    parser.add_argument(
        "--output",
        type=Path,
        default=DEFAULT_OUTPUT_PATH,
        help=f"Destination path (default: {DEFAULT_OUTPUT_PATH}).",
    )
    parser.add_argument(
        "--sha256",
        default=os.environ.get("MODEL_SHA256", ""),
        help="Optional expected SHA-256 hex digest for integrity verification.",
    )
    parser.add_argument(
        "--force",
        action="store_true",
        help="Re-download even if output file already exists.",
    )
    return parser.parse_args()


def main() -> int:
    args = parse_args()
    url = args.url.strip()
    if not url and args.hf_repo.strip():
        url = build_hf_url(args.hf_repo, args.hf_file, args.hf_revision)

    auth_token = os.environ.get("HF_TOKEN") or os.environ.get("MODEL_AUTH_TOKEN")
    expected_sha256 = args.sha256.strip() or None

    try:
        download_model(
            url=url,
            output_path=args.output,
            expected_sha256=expected_sha256,
            auth_token=auth_token,
            force=args.force,
        )
    except Exception as exc:
        print(f"ERROR: {exc}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
