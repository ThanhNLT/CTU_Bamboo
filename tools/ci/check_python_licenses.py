# Bamboo - DX-OS Open-Core
# @version 1.0.1
# @author CTUBamboo
# @copyright Copyright 2026 Bamboo
# @license Apache-2.0
# @see https://github.com/ThanhNLT/CTU_Bamboo, Bamboo project
#
# Licensed under the Apache License, Version 2.0 (the "License");
# you may not use this file except in compliance with the License.
# You may obtain a copy of the License at
#
#     http://www.apache.org/licenses/LICENSE-2.0
#
# Unless required by applicable law or agreed to in writing, software
# distributed under the License is distributed on an "AS IS" BASIS,
# WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
# See the License for the specific language governing permissions and
# limitations under the License.

"""Kiểm giấy phép mọi gói Python khóa trong uv.lock (giống tools/ci/check_licenses.mjs cho web).

Đọc tên và phiên bản từ các tệp uv.lock, lấy giấy phép từ metadata trên PyPI (License-Expression, trường License,
classifier "License ::"), quy về SPDX rồi so với danh sách cho phép. Gói copyleft hoặc không phải nguồn mở chỉ qua
được khi có trong EXCEPTIONS kèm lý do (khớp NOTICE). Chỉ dùng thư viện chuẩn.

    python3 tools/ci/check_python_licenses.py uv.lock services/ocr/uv.lock
"""

import json
import re
import sys
import tomllib
import urllib.request
from concurrent.futures import ThreadPoolExecutor

ALLOWED = {
    "MIT",
    "MIT-0",
    "MIT-CMU",
    "HPND",
    "ISC",
    "Apache-2.0",
    "BSD-2-Clause",
    "BSD-3-Clause",
    "0BSD",
    "PSF-2.0",
    "Python-2.0",
    "Unlicense",
    "CC0-1.0",
    "Zlib",
    "CNRI-Python",
}

# Gói ngoài danh sách cho phép: dùng như thư viện hoặc công cụ, không sửa mã (xem NOTICE, docs/thiet-ke/09).
EXCEPTIONS = {
    "psycopg": "LGPL-3.0-only, dùng như thư viện, không sửa",
    "psycopg-binary": "LGPL-3.0-only, dùng như thư viện, không sửa",
    "psycopg-pool": "LGPL-3.0-only, dùng như thư viện, không sửa",
    "certifi": "MPL-2.0, dùng nguyên bản",
    "tqdm": "MPL-2.0 AND MIT, dùng nguyên bản",
    "paho-mqtt": "EPL-2.0 OR BSD-3-Clause, chọn BSD-3-Clause",
    "crc32c": "LGPL-2.1-or-later, phụ thuộc gián tiếp của OCR, dùng như thư viện",
    "python-bidi": "LGPL-3.0-or-later, phụ thuộc gián tiếp của OCR, dùng như thư viện",
    "reuse": "GPL-3.0-or-later, chỉ là công cụ kiểm ở máy phát triển và CI, không phân phối",
    "triton": "MIT, metadata PyPI không ghi giấy phép",
    "python-debian": "GPL-2.0-or-later, phụ thuộc của công cụ reuse, không phân phối",
    "docutils": "Public Domain, BSD, PSF; vài tệp công cụ GPL không dùng; chỉ dùng dựng tài liệu Sphinx",
    "ujson": "BSD-3-Clause AND TCL (giấy phép dễ dãi kiểu BSD), phụ thuộc gián tiếp của OCR",
}
NVIDIA_PREFIX = "nvidia-"  # CUDA, cuDNN: NVIDIA Software License, chỉ tải lúc chạy khi có GPU, không phân phối

# Quy tên giấy phép tự do (trường License, classifier) về SPDX.
ALIASES = [
    (r"^(the )?mit( license)?$|^expat$|osi approved :: mit license$", "MIT"),
    (r"^mit-cmu$|historical permission notice and disclaimer", "MIT-CMU"),
    (
        r"apache( software)?( license)?[ ,-]*(version )?2(\.0)?|^apache$|osi approved :: apache software license$",
        "Apache-2.0",
    ),
    (r"^bsd-2-clause$|^(simplified|freebsd) bsd|bsd 2-clause", "BSD-2-Clause"),
    (
        r"^bsd-3-clause$|^(new|modified|revised) bsd|bsd 3-clause|3-clause bsd|^bsd( license)?$|osi approved :: bsd license$",
        "BSD-3-Clause",
    ),
    (r"^isc( license)?|osi approved :: isc license", "ISC"),
    (r"python software foundation|^psf|^psf-2\.0$", "PSF-2.0"),
    (r"^(the )?unlicense|osi approved :: the unlicense", "Unlicense"),
    (r"mozilla public license 2\.0|^mpl-2\.0$|^mpl 2\.0$", "MPL-2.0"),
    (r"^zlib", "Zlib"),
]


def spdx_terms(expr: str) -> set[str]:
    """Các mã giấy phép trong một biểu thức SPDX (bỏ AND, OR, WITH, ngoặc)."""
    return {t for t in re.split(r"[\s()]+", expr) if t and t not in {"AND", "OR", "WITH"}}


def normalize(text: str) -> str | None:
    t = " ".join(text.strip().lower().split())
    for pattern, spdx in ALIASES:
        if re.search(pattern, t):
            return spdx
    return None


def classify(info: dict) -> tuple[str, bool]:
    """Trả về (giấy phép, có đạt không) từ metadata PyPI của một bản phát hành."""
    expr = (info.get("license_expression") or "").strip()
    if expr:
        terms = spdx_terms(expr)
        if " OR " in f" {expr} ":
            return expr, any(t in ALLOWED for t in terms)
        return expr, terms <= ALLOWED
    raw = (info.get("license") or "").strip()
    if raw and len(raw) < 120:
        terms = spdx_terms(raw) if re.fullmatch(r"[A-Za-z0-9.+\-() ]+", raw) else set()
        if terms and terms <= ALLOWED:
            return raw, True
        spdx = normalize(raw)
        if spdx:
            return spdx, spdx in ALLOWED
    found = []
    for c in info.get("classifiers") or []:
        if c.startswith("License ::"):
            spdx = normalize(c)
            found.append(spdx or c.removeprefix("License :: "))
    if found:
        return " / ".join(found), all(f in ALLOWED for f in found)
    if raw:
        spdx = normalize(raw.splitlines()[0])
        if spdx:
            return spdx, spdx in ALLOWED
    return "không rõ", False


def fetch(name: str, version: str) -> dict:
    url = f"https://pypi.org/pypi/{name}/{version}/json"
    req = urllib.request.Request(url, headers={"User-Agent": "bamboo-license-check"})
    for attempt in range(3):
        try:
            with urllib.request.urlopen(req, timeout=30) as resp:
                return json.load(resp)["info"]
        except OSError:
            if attempt == 2:
                raise
    raise AssertionError


def packages(lock_paths: list[str]) -> dict[tuple[str, str], list[str]]:
    out: dict[tuple[str, str], list[str]] = {}
    for path in lock_paths:
        with open(path, "rb") as f:
            lock = tomllib.load(f)
        for pkg in lock.get("package", []):
            if "registry" not in pkg.get("source", {}):
                continue  # gói của chính dự án (virtual, editable)
            out.setdefault((pkg["name"], pkg["version"]), []).append(path)
    return out


def main(lock_paths: list[str]) -> int:
    pkgs = packages(lock_paths)
    with ThreadPoolExecutor(max_workers=16) as pool:
        infos = dict(zip(pkgs, pool.map(lambda k: fetch(*k), pkgs), strict=True))
    counts: dict[str, int] = {}
    bad = []
    for (name, version), info in sorted(infos.items()):
        lic, ok = classify(info)
        if name.startswith(NVIDIA_PREFIX):
            lic, ok = "NVIDIA Software License (chỉ tải lúc chạy, không phân phối)", True
        elif not ok and name in EXCEPTIONS:
            lic, ok = f"{lic} — ngoại lệ: {EXCEPTIONS[name]}", True
        key = "ngoại lệ đã ghi (EXCEPTIONS)" if "ngoại lệ" in lic else lic
        counts[key] = counts.get(key, 0) + 1
        if not ok:
            bad.append(f"  {name} {version}: {lic} ({', '.join(pkgs[(name, version)])})")
    for lic, n in sorted(counts.items(), key=lambda kv: -kv[1]):
        print(f"{lic}: {n}")
    if bad:
        print(f"\nLỖI: {len(bad)} gói Python có giấy phép ngoài danh sách cho phép, chưa ghi ngoại lệ:")
        print("\n".join(bad))
        return 1
    print(f"\nĐạt: {len(pkgs)} gói Python trong {', '.join(lock_paths)} dùng giấy phép được phép hoặc ngoại lệ đã ghi.")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:] or ["uv.lock", "services/ocr/uv.lock"]))
