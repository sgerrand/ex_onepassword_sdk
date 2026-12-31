# 1Password SDK core

`core.wasm` is 1Password's own SDK core. It is copied, unchanged, from
[onepassword-sdk-go](https://github.com/1Password/onepassword-sdk-go) and is
under the MIT licence in this folder.

- SDK version: 0.5.0 (core build `0050001`), plus a newer core from `main` that is not in a release yet
- Commit: `8ae1c33aa8af65e842c07b8bdfaa3ab41908fb78`
- Source path: `internal/wasm/core.wasm`
- SHA-256: `bab69a94b8a8efee608409d46d79a9a7d3ec5ac4a16985d6dd6104039ad2faae`

To update it, run `scripts/update_core.sh`, which also changes the details above.
Then run all tests, including the live ones. The Update core workflow looks for a
new release each week and opens a pull request.

The file is stored with Git LFS.
