from __future__ import annotations

import os
import sys

# Loaded at interpreter startup via _pytorch_repo_shadow_guard.pth.
# Keep module-level imports strictly to os and sys so non-torch commands pay
# only a single os.path.exists check in install().

_SKIP_ENV = "_PYTORCH_REPO_SHADOW_GUARD_SKIP"
_WHEEL_PACKAGES = frozenset(("torch", "functorch", "torchgen"))


def _is_editable_or_skipped(site_dir: str) -> bool:
    if os.environ.get(_SKIP_ENV) or "_PYPROJECT_HOOKS_BUILD_BACKEND" in os.environ:
        return True
    if "_editable_skbc_torch" in sys.modules:
        return True
    for finder in sys.meta_path:
        mod = type(finder).__module__
        if mod == "_editable_skbc_torch" or mod.startswith("__editable___torch_"):
            return True
    return any(
        os.path.exists(os.path.join(site_dir, marker))
        for marker in ("_editable_skbc_torch.pth", "_editable_skbc_torch.py", "torch.egg-link")
    )


class _PyTorchRepoShadowGuardFinder:
    def __init__(self, site_dir: str, site_global_deps: str) -> None:
        self.site_packages_dir = site_dir
        self._site_prefix = site_dir + os.sep
        self._site_global_deps = site_global_deps

    def find_spec(self, fullname: str, path: object = None, target: object = None) -> object:
        if path is not None or fullname not in _WHEEL_PACKAGES:
            return None
        if not os.path.exists(self._site_global_deps) or _is_editable_or_skipped(self.site_packages_dir):
            return None
        if fullname == "torchgen":
            torch_file = getattr(sys.modules.get("torch"), "__file__", None) or ""
            if not torch_file.startswith(self._site_prefix):
                return None
        import importlib.machinery

        return importlib.machinery.PathFinder.find_spec(
            fullname, [self.site_packages_dir], target  # type: ignore[arg-type]
        )


def install() -> None:
    site_dir = os.path.abspath(os.path.dirname(__file__))
    site_global_deps = os.path.join(site_dir, "torch", "lib", "libtorch_global_deps.so")
    if not os.path.exists(site_global_deps):
        return
    for finder in sys.meta_path:
        if (
            type(finder).__name__ == "_PyTorchRepoShadowGuardFinder"
            and getattr(finder, "site_packages_dir", None) == site_dir
        ):
            return
    guard = _PyTorchRepoShadowGuardFinder(site_dir, site_global_deps)
    for idx, finder in enumerate(sys.meta_path):
        if getattr(finder, "__name__", None) == "PathFinder":
            sys.meta_path.insert(idx, guard)
            return
    sys.meta_path.append(guard)
