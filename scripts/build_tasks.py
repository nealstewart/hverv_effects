#!/usr/bin/env python3
"""Cross-platform build tasks invoked by `[tool.pixi.tasks]` in pyproject.toml."""

from __future__ import annotations

import argparse
import concurrent.futures
import json
import os
import platform
import shutil
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
EFFECTS_DIR = ROOT / "effects"


def _find_pedal_lib_dir() -> Path:
    env_sdk = os.environ.get("FAUST2ZD2_SDK_DIR", "").strip()
    if env_sdk:
        cand = Path(env_sdk).resolve() / "faust2zd2" / "lib"
        if cand.is_dir():
            return cand
    import faust2zd2  # noqa: PLC0415

    pkg_lib = Path(faust2zd2.__file__).resolve().parent / "lib"
    if pkg_lib.is_dir():
        return pkg_lib
    raise FileNotFoundError("Could not locate faust2zd2/lib/pedal.lib")


def _find_vst_builder_dir() -> Path | None:
    for cand in (
        Path(os.environ.get("FAUST2ZD22VST_DIR", "")) if os.environ.get("FAUST2ZD22VST_DIR") else None,
        ROOT / "builder",
        ROOT.parent / "faust2zd22vst",
        ROOT.parent / "faust2vst3",
    ):
        if cand and (cand / "faust2zd22vst3" / "cli.py").is_file() and (cand / "template").is_dir():
            return cand.resolve()
    return None


def cmd_vst3(args: argparse.Namespace) -> int:
    pedal_lib_dir = _find_pedal_lib_dir()
    out_dir = (ROOT / args.out).resolve()
    version = args.version or os.environ.get("PLUGIN_VERSION") or "1.2.0"

    builder_dir = _find_vst_builder_dir()
    env = os.environ.copy()
    if builder_dir is not None:
        env["PYTHONPATH"] = os.pathsep.join(
            [str(builder_dir)] + ([env["PYTHONPATH"]] if env.get("PYTHONPATH") else [])
        )

    cmd = [
        sys.executable,
        "-u",
        "-m",
        "faust2zd22vst3",
        str(EFFECTS_DIR),
        str(out_dir),
        "-I",
        str(pedal_lib_dir),
        "--name",
        args.name,
        "--manufacturer",
        args.manufacturer,
        "--version",
        version,
    ]
    if args.install:
        cmd.append("--install")
    if platform.system() == "Darwin" and (args.universal or args.package):
        cmd.extend(["--osx-arch", "arm64;x86_64", "--osx-deployment-target", "11.0"])

    subprocess.run(cmd, env=env, check=True)

    if args.package:
        bundle = out_dir / f"{args.name}.vst3"
        if platform.system() == "Darwin":
            subprocess.run(["codesign", "--force", "--deep", "--sign", "-", str(bundle)], check=True)
            zip_path = out_dir / f"{args.name}-macOS-Universal.vst3.zip"
            subprocess.run(["ditto", "-c", "-k", "--keepParent", str(bundle), str(zip_path)], check=True)
            print(f"[hverv_effects] Packaged {zip_path}", flush=True)
        elif platform.system() == "Windows":
            zip_path = out_dir / f"{args.name}-Windows-x64.vst3.zip"
            if zip_path.exists():
                zip_path.unlink()
            shutil.make_archive(str(zip_path.with_suffix("")), "zip", root_dir=str(out_dir), base_dir=bundle.name)
            print(f"[hverv_effects] Packaged {zip_path}", flush=True)
    return 0


def cmd_kernels(_args: argparse.Namespace) -> int:
    from faust2zd2.faust_bridge import compile_dsp_to_kernel  # noqa: PLC0415
    from faust2zd2.target_resolver import list_faust_effect_dirs  # noqa: PLC0415

    dirs = list_faust_effect_dirs(EFFECTS_DIR)
    print(f"[hverv_effects] Generating C674x/WASM kernels for {len(dirs)} effects...", flush=True)

    def _build_one(d: Path) -> str:
        dsp = d / f"{d.name}.dsp"
        res = compile_dsp_to_kernel(dsp)
        gen = d / "gen"
        gen.mkdir(parents=True, exist_ok=True)
        (gen / f"{d.name}.c").write_text(res.kernel_c, encoding="utf-8")
        (gen / "manifest.json").write_text(json.dumps(res.manifest, indent=2), encoding="utf-8")
        return d.name

    with concurrent.futures.ThreadPoolExecutor(max_workers=max(1, min(8, os.cpu_count() or 4))) as pool:
        for name in pool.map(_build_one, dirs):
            print(f"  OK: {name}", flush=True)
    return 0


def cmd_pages(args: argparse.Namespace) -> int:
    cmd_kernels(args)

    sdk_dir = Path(os.environ.get("FAUST2ZD2_SDK_DIR", ROOT / "faust2zd2-sdk")).resolve()
    if not (sdk_dir / "web" / "build_wasm.py").is_file():
        sibling = ROOT.parent / "zoom-faust-fx"
        if (sibling / "web" / "build_wasm.py").is_file():
            sdk_dir = sibling
        else:
            raise FileNotFoundError(
                f"faust2zd2 web/ directory not found at {sdk_dir}. Set FAUST2ZD2_SDK_DIR."
            )

    env = os.environ.copy()
    env["FAUST2ZD2_EFFECTS_DIR"] = str(EFFECTS_DIR)
    env["FAUST2ZD2_AUDITIONER_ONLY"] = "1"
    env.setdefault("FAUST2ZD2_SITE_TITLE", "HvervEffects")
    env.setdefault("FAUST2ZD2_SITE_LOGO", "HV")
    env.setdefault(
        "FAUST2ZD2_SITE_SUBTITLE",
        "60-Effect WASM Pedalboard · 44.1 kHz / 16-sample blocks",
    )
    env.setdefault(
        "FAUST2ZD2_SITE_LINKS",
        json.dumps([
            {
                "label": "Download VST3",
                "href": "https://github.com/nealstewart/hverv_effects/releases",
                "title": "Download HvervEffects VST3 for macOS and Windows",
            },
            {
                "label": "Built with faust2zd2",
                "href": "https://nealstewart.github.io/faust2zd2/",
                "title": "Built with faust2zd2 — Faust DSP SDK & Studio for Zoom MS Plus",
            },
        ]),
    )
    subprocess.run([sys.executable, "-u", str(sdk_dir / "web" / "build_wasm.py")], cwd=str(sdk_dir), env=env, check=True)

    site_dir = (ROOT / args.out).resolve()
    if site_dir.exists():
        shutil.rmtree(site_dir)
    site_dir.mkdir(parents=True, exist_ok=True)

    web_dir = sdk_dir / "web"
    for fname in ("index.html", "app.js", "styles.css", "worklet-processor.js"):
        src = web_dir / fname
        if src.is_file():
            shutil.copy2(src, site_dir / fname)
    for dname in ("js", "vendor", "dist"):
        src = web_dir / dname
        if src.is_dir():
            shutil.copytree(src, site_dir / dname)
    (site_dir / ".nojekyll").write_text("", encoding="utf-8")
    print(f"[hverv_effects] Staged GitHub Pages Auditioner site at {site_dir}", flush=True)
    return 0


def main() -> int:
    p = argparse.ArgumentParser(prog="build_tasks")
    sub = p.add_subparsers(dest="cmd", required=True)

    p_vst = sub.add_parser("vst3", help="Build HvervEffects.vst3 via faust2zd22vst3")
    p_vst.add_argument("--name", default="HvervEffects")
    p_vst.add_argument("--manufacturer", default="Hverv")
    p_vst.add_argument("--version", default=None)
    p_vst.add_argument("--out", default="out")
    p_vst.add_argument("--install", action="store_true")
    p_vst.add_argument("--universal", action="store_true")
    p_vst.add_argument("--package", action="store_true")
    p_vst.set_defaults(func=cmd_vst3)

    p_k = sub.add_parser("kernels", help="Generate C674x/WASM kernels from effects/*/*.dsp")
    p_k.set_defaults(func=cmd_kernels)

    p_pg = sub.add_parser("pages", help="Generate kernels, WASM, Studio docs, and stage _site/")
    p_pg.add_argument("--out", default="_site")
    p_pg.set_defaults(func=cmd_pages)

    args = p.parse_args()
    return args.func(args)


if __name__ == "__main__":
    raise SystemExit(main())
