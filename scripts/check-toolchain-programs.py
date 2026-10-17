#!/usr/bin/env python3
"""Offline execution probes against explicit, existing toolchain components."""

import argparse
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--compiler", type=Path, required=True)
    parser.add_argument("--cabal", type=Path, required=True)
    parser.add_argument("--expected-version", required=True)
    parser.add_argument("--fixtures", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    output = args.output.resolve()
    output.mkdir(parents=True, exist_ok=False)
    root = Path(tempfile.mkdtemp(prefix="toolchain-programs-"))
    home = root / "home"
    home.mkdir()
    config = home / "config"
    config.write_text(f"active-repositories: :none\nremote-repo-cache: {home / 'packages'}\nstore-dir: {home / 'store'}\n")
    env = dict(os.environ, HOME=str(home), CABAL_CONFIG=str(config),
               GHC_ENVIRONMENT="-", XDG_CACHE_HOME=str(home / "cache"),
               XDG_CONFIG_HOME=str(home / "config-dir"),
               PATH=str(args.compiler / "bin") + os.pathsep + os.environ["PATH"])
    for name in ("GHC_PACKAGE_PATH", "GHC_PACKAGE_ENVIRONMENT", "CABAL_DIR", "NIX_GHC", "NIX_GHCPKG", "NIX_GHC_LIBDIR"):
        env.pop(name, None)
    ghc = str(args.compiler / "bin/ghc")
    ghc_pkg = str(args.compiler / "bin/ghc-pkg")
    cabal = str(args.cabal / "bin/cabal")
    commands = []

    def run(command, cwd=root, success=True):
        result = subprocess.run(list(map(str, command)), cwd=cwd, env=env,
                                stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                                text=True, timeout=180)
        log = output / f"command-{len(commands):02d}.log"
        log.write_text(result.stdout)
        commands.append({"command": list(map(str, command)), "exitCode": result.returncode,
                         "log": log.name})
        if success and result.returncode:
            raise RuntimeError(f"Command failed: {command}\n{result.stdout[-10000:]}")
        return result

    version = run([ghc, "--numeric-version"]).stdout.strip()
    if version != args.expected_version:
        raise ValueError(f"Wrong compiler: {version}; expected {args.expected_version}")
    cabal_version = run([cabal, "--numeric-version"]).stdout.strip()
    setup_version = run([ghc_pkg, "field", "Cabal", "version", "--simple-output"]).stdout.strip()
    if not re.fullmatch(r"\d+(?:\.\d+)+", setup_version):
        raise ValueError(f"Ambiguous registered Cabal library: {setup_version}")
    direct = root / "direct"
    direct.mkdir()
    shutil.copyfile(args.fixtures / "Main.hs", direct / "Main.hs")
    run([ghc, "-package", "containers", "Main.hs", "-o", "program"], direct)
    if run([direct / "program"]).stdout.strip() != "toolchain-ok":
        raise ValueError("Direct program returned the wrong result")
    simple = root / "simple"
    simple.mkdir()
    shutil.copyfile(args.fixtures / "simple/toolchain-simple.cabal", simple / "toolchain-simple.cabal")
    shutil.copyfile(args.fixtures / "Main.hs", simple / "Main.hs")
    (simple / "cabal.project").write_text("packages: .\nactive-repositories: :none\nwrite-ghc-environment-files: never\n")
    common = ["--offline", "--with-compiler=" + ghc, "--with-hc-pkg=" + ghc_pkg]
    run([cabal, "v2-build", "all", *common], simple)
    binary = run([cabal, "list-bin", "exe:toolchain-simple", *common], simple).stdout.strip()
    if run([binary]).stdout.strip() != "toolchain-ok":
        raise ValueError("Offline Cabal program returned the wrong result")
    executable_formats = {"3.14": "passed"}
    for format_version in ("3.16", "99.0"):
        work = root / ("simple-" + format_version)
        work.mkdir()
        shutil.copyfile(args.fixtures / "simple/toolchain-simple.cabal", work / "toolchain-simple.cabal")
        shutil.copyfile(args.fixtures / "Main.hs", work / "Main.hs")
        metadata = work / "toolchain-simple.cabal"
        metadata.write_text(metadata.read_text().replace("cabal-version: 3.14", "cabal-version: " + format_version))
        (work / "cabal.project").write_text("packages: .\nactive-repositories: :none\nwrite-ghc-environment-files: never\n")
        result = run([cabal, "v2-build", "all", *common], work, success=format_version == "3.16")
        if format_version == "99.0":
            if result.returncode == 0 or not re.search(r"(?is)(requires.*Cabal|unsupported.*(cabal|version)|cabal-version.*(supported|unknown)|Unknown Cabal spec)", result.stdout):
                raise ValueError("Future format did not fail for a format reason:\n" + result.stdout)
            executable_formats[format_version] = "unsupported-format"
        else:
            binary = run([cabal, "list-bin", "exe:toolchain-simple", *common], work).stdout.strip()
            if run([binary]).stdout.strip() != "toolchain-ok":
                raise ValueError("Cabal 3.16 format program returned the wrong result")
            executable_formats[format_version] = "passed"
    # This driver is linked to the compiler's boot Cabal, independently of cabal-install.
    driver = root / "setup-driver"
    driver.mkdir()
    shutil.copyfile(args.fixtures / "custom/Setup.hs", driver / "Setup.hs")
    run([ghc, "-package", "Cabal", "Setup.hs", "-o", "setup"], driver)
    formats = {}
    setup_minor = tuple(map(int, setup_version.split(".")[:2]))
    if setup_minor < (3, 14):
        raise ValueError("Required Custom Setup format 3.14 is unavailable")
    template = (args.fixtures / "custom/toolchain-custom.cabal.in").read_text()
    for format_version in ("3.14", "3.16", "99.0"):
        work = root / ("custom-" + format_version)
        work.mkdir()
        shutil.copyfile(args.fixtures / "Main.hs", work / "Main.hs")
        (work / "toolchain-custom.cabal").write_text(template.replace("@FORMAT@", format_version))
        expected = tuple(map(int, format_version.split("."))) <= setup_minor
        result = run([driver / "setup", "configure", "--with-compiler=" + ghc,
                      "--with-hc-pkg=" + ghc_pkg, "--package-db=clear", "--package-db=global"],
                     work, success=expected)
        if not expected:
            if result.returncode == 0 or not re.search(
                    r"(?is)(requires.*Cabal|unsupported.*(cabal|version)|cabal-version.*(supported|unknown)|Unknown Cabal spec)", result.stdout):
                raise ValueError(f"Unsupported format {format_version} did not fail for a format reason:\n{result.stdout}")
            formats[format_version] = "unsupported-format"
        else:
            run([driver / "setup", "build"], work)
            if run([work / "dist/build/toolchain-custom/toolchain-custom"]).stdout.strip() != "toolchain-ok":
                raise ValueError("Custom Setup program returned the wrong result")
            formats[format_version] = "passed"
    receipt = {"schemaVersion": 1, "status": "passed", "compilerVersion": version,
               "cabalExecutableVersion": cabal_version,
               "probes": {name: {"status": "passed"} for name in ("ghc-direct", "cabal-offline", "custom-setup")},
               "observations": {"setupCabalVersion": setup_version,
                                "cabalExecutableFormats": executable_formats,
                                "setupSupportedFormats": [v for v, status in formats.items() if status == "passed"],
                                "setupFormats": formats},
               "isolation": {"activeRepositories": ":none", "offline": True,
                             "freshHome": True, "packageEnvironment": "-",
                             "workDirectory": "builder-temporary-directory"},
               "commands": commands}
    (output / "receipt.json").write_text(json.dumps(receipt, indent=2, sort_keys=True) + "\n")
    shutil.rmtree(root)
    print(f"GHC {version}: direct, offline Cabal and Custom Setup probes passed")


if __name__ == "__main__":
    main()
