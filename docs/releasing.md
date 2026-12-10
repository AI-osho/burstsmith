# Releasing

The npm package `burstsmith` (the MCP server with BurstSmith bundled) is published from GitHub Actions with npm
trusted publishing and staged publishing: the workflow stages the package, and it only goes live after a maintainer
approves it with two-factor authentication.

## One-time setup

1. A trusted publisher can only be added to a package that exists. Publish the first version by hand from the
   tarball attached to its GitHub release: `npm publish ./burstsmith-X.Y.Z.tgz --access public` (keep the `./`).
2. On npmjs.com open **burstsmith › Settings › Trusted Publisher**, choose **GitHub Actions** and enter:

   | Field | Value |
   |---|---|
   | Organization or user | `AI-osho` |
   | Repository | `burstsmith` |
   | Workflow filename | `release.yml` |
   | Environment | `npm` |
   | Allowed actions | staged publishing only |

3. In the GitHub repository, create the environment `npm` (Settings › Environments).

## Each release

1. A pull request sets the version in `mcp/package.json` (run `npm install` for the lock file), `project.godot`
   (`config/version`), `fx/lib/exporter.gd` (`VERSION`) and the install pins in the READMEs, and adds the
   `## X.Y.Z — date` section to `CHANGELOG.md`. CI must be green.
2. After merging: `git tag vX.Y.Z && git push origin vX.Y.Z`. The Release workflow
   - checks that the tag, `package.json`, `project.godot` and the CHANGELOG agree;
   - type-checks, builds, runs the unit tests and checks the package contents (`npm run check-pack`);
   - packs the tarball, writes `SHA256SUMS.txt` and runs `npm publish --dry-run` on it;
   - creates the GitHub release with the tarball and the CHANGELOG section as notes;
   - stages exactly that tarball on npm (`npm stage publish`).
3. **Approve on npm**: `npm stage list burstsmith` → `npm stage approve <id>` (2FA), or npmjs.com › burstsmith ›
   Staged Packages.
4. **Check**: `npm view burstsmith dist-tags.latest --prefer-online` shows X.Y.Z, and
   `npx -y burstsmith@X.Y.Z --help` prints the usage.
