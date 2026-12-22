# Adding a feature

1. Create `features/<name>/feature.toml` with `description` and optional
   `packages`, `requires` and `build_packages` arrays.
2. Put files at their destination paths under `rootfs/`; mark executable files
   executable in Git. Optional `setup.sh` runs as root after the overlay.
   For native builds add `build/build.sh` and place its install tree under
   `/out/<name>/`; only that output enters the final image.
3. Add the feature to a profile under `profiles/`, then run `list-features` to
   confirm dependency order. Add runtime checks in optional `verify.sh`.
4. Run `python3 -m tools.akb lint`, `python3 -m unittest discover -s tests`,
   then `python3 -m tools.akb build`, `verify` and `package`.
