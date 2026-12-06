# Cutting a release

Releases are built and published by `.github/workflows/release.yml` when a `v*` tag is pushed.
The workflow runs the full suite once, exports Windows, Linux and macOS in parallel, signs
`latest.json` with `release/package.sh`, creates the GitHub Release and re-downloads every asset to
check it against `SHA256SUMS.txt`.

## Steps

1. Bump the version everywhere it is written, all to the same `X.Y.Z`:
   - `src/app/version.gd`: `const CURRENT := "X.Y.Z"`
   - `export_presets.cfg`: `application/short_version`, `application/version`, and each
     `application/product_version`
2. Add `release-notes/X.Y.Z.md`. If it is missing, the release falls back to GitHub's generated
   notes.
3. Merge to `main`, then tag and push the tag:

   ```sh
   git tag vX.Y.Z
   git push origin vX.Y.Z
   ```

A tag with a suffix (`vX.Y.Z-rc1`) is published as a pre-release, so installed copies are not
offered it. To re-run for a tag that is already pushed, use **Actions → release → Run workflow**
and enter the tag. The run stops early if the tag and the version in the tree disagree, or if a
release for the tag already exists.

## One-time setup: the signing secret

The workflow signs the manifest with the update key, read from the repository secret
`LOTHAL_UPDATE_PRIVATE_KEY`. Set it once from the key on the release machine:

```sh
gh secret set LOTHAL_UPDATE_PRIVATE_KEY < ~/.lothal/update_private.pem
```

This key cannot be rotated: every installed copy checks against `keys/update_public.pem`. Its
backups are in the login Keychain and an encrypted archive. If either GitHub or the key is ever
compromised, remove the secret (`gh secret delete LOTHAL_UPDATE_PRIVATE_KEY`) before doing anything
else.

## By hand

The scripts still work locally: `./build_macos.sh`, then `release/package.sh X.Y.Z` with the
Windows and Linux exports from `windows.yml` and `linux.yml` placed in `build/windows` and
`build/linux`.
