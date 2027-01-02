# Az Release Updater

Magisk module for scanning repositories owned by a GitHub account and installing/updating standalone APK assets attached to each repository's latest stable GitHub Release.

## Safety

- Detects `com.android.vending` as the installer and never updates those apps.
- Updates a non-Play install only when the release APK has a higher `versionCode`.
- Uses Android PackageManager for installation. PackageManager rejects update APKs signed with an incompatible certificate; the module never uninstalls an app to work around that.
- Fails closed when APK package/version metadata cannot be read.
- Does not downgrade, uninstall apps, or install source archives.
- Logs outcomes to `/data/adb/modules/az_release_updater/updater.log`.

## Requirements

- Magisk and root.
- `curl`, `unzip`, and an Android-compatible `aapt` executable available to the service environment.
- Network access to GitHub API and release asset hosts.

`aapt` is required because APK filenames are not a reliable source of package identity or version. If unavailable, the scan stops without installing anything. Set `AAPT_BIN` to its absolute path in `config.conf`.

## Install and run

1. Package the contents of this directory as a Magisk module ZIP, preserving the directory structure, then flash it in Magisk.
2. Reboot and edit `/data/adb/modules/az_release_updater/config.conf`.
3. Run manually:

   ```sh
   su -c /data/adb/modules/az_release_updater/action.sh scan
   ```

4. Check status/logs:

   ```sh
   su -c /data/adb/modules/az_release_updater/action.sh status
   ```

The module scans shortly after boot, then every six hours.

## Configuration

- `GITHUB_OWNER`: defaults to `HereLiesAz`.
- `GITHUB_TOKEN`: optional token for private repositories. Use read-only repository access and keep the token private.
- `AAPT_BIN`: `aapt` path.
- `EXCLUDED_REPOS`: comma-separated repository names.
- `EXCLUDED_PACKAGES`: comma-separated package IDs.
- `MAX_APK_BYTES`: maximum APK size, default 300 MiB.

Without a token, GitHub's public repository API is used. A token is needed for private repository discovery and release access.

## Scope and limitations

- Only the latest published stable release is checked. Repositories without a stable release are skipped.
- Only standalone `.apk` release assets are supported. `.apks`, `.xapk`, and split APK sets are not installed.
- Multiple APK assets are inspected independently.
- This first version requires `aapt`; it does not bundle a platform-specific binary.
- Play Store detection relies on Android's reported installer source. If the OS cannot report an installer, the app is treated as non-Play. Verify this behavior on the target ROM before enabling unattended updates.
- A newly discovered APK is installed based on its presence as a release asset in a repository owned by the configured account. Review release assets and exclusions before first use.

## Troubleshooting

- `aapt not found`: set `AAPT_BIN` to an Android-compatible executable.
- `Cannot read APK metadata`: check APK integrity and `aapt` compatibility.
- API errors: check network, token permissions, and rate limits.
- `INSTALL_FAILED_UPDATE_INCOMPATIBLE`: release signing key differs. The module leaves the installed app intact.
