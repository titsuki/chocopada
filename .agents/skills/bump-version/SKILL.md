---
name: bump-version
description: Manage ChocoPada workbook and saved progress format versions or prepare and resume an iPad app release, PR, tag or GitHub Release. Skip routine workbook content edits and dependency updates.
---

# Release ChocoPada for iPad

Run from the root of `ChocoPada-iPad`. Choose the data format or app release workflow according to the request. Preparing a bump does not authorize publication.

## Data format changes

- Inspect `Workbook.currentSchema` (new files) and `Workbook.supportedSchemas` (published definitions) in `ChocoPada.swiftpm/Workbook.swift` and the corresponding `Schemas/workbook-vX.Y.Z.schema.json`. The reader accepts all minor and patch versions within each listed major. Only add optional fields that older readers can safely ignore within a major. Recommend the oldest schema that provides the features a workbook needs.
- Manage the workbook `schema`, per-workbook `version`, saved progress `version` and app display version independently. Use X.Y.Z strings for all four. Bump major for breaking changes, minor for compatible additions and patch for fixes. Reset lower components to zero.
- When the workbook JSON contract changes, add the next numbered definition with its own `properties.schema.const` and preserve prior definitions. Update the Swift reader, validator and writer together. Check the schema before decoding version-specific fields. Keep older workbooks and backups readable through explicit decoding or migration. Reject unsupported formats before installation.
- For a saved progress format change, update `Progress.currentVersion` and the decoder in `ChocoPada.swiftpm/Progress.swift`. Test integer backups, nested workbooks, bundled revisions, sessions, scores, reviews and rejection of unsupported formats. Preserve progress when only the representation of a workbook revision changes.
- Document compatibility and examples in `README.md`. Check the bundled workbooks and retain tests for earlier formats. When changing legacy import support, update `LEGACY_IMPORTS` in `scripts/release.py` and its release tests. Run `python3 Tests/test_workbook_schema.py -v` (requires Python jsonschema), `python3 Tests/test_release.py -v`, `Tests/run.sh` and `git diff --check`.
- For a data format request without an app release, finish here. The release helper changes app metadata and release notes only.

## App releases

Resume at the first incomplete step after checking the branch, diff, PR, tags and release. If the user gives no target, propose a version based on the changes and confirm the target before creating the branch.

## Release credentials

Local checks, preparation and tests need no token. For GitHub operations, verify that the remote matches the intended repository before sending credentials. The expected repository is `titsuki/ChocoPada-iPad`. If there is no remote, continue local work and report that the destination is unverified.

Use anonymous HTTPS for public reads. For writes use a short-lived fine-grained PAT scoped to this repository alone. The full workflow needs **Contents** and **Pull requests** read/write. Publishing an already merged version needs only **Contents** write and the automatic **Metadata** read access.

Inject `CHOCOPADA_IPAD_RELEASE_TOKEN` from the maintainer's secret manager only into the process making the authenticated request. Keep it out of chat, command arguments, URLs, logs, Git configuration, tests, Swift sources and app resources. Verify the intended scope if unknown.

Use `https://github.com/titsuki/ChocoPada-iPad.git` for Git pushes with a process-local credential helper restricted to that HTTPS host and path. Disable inherited helpers, interactive prompts and URL rewrites. Use the Authorization header for GitHub REST requests under `https://api.github.com/repos/titsuki/ChocoPada-iPad`. Do not follow redirects with credentials. If the token is missing or access is denied, report the blocked operation and continue independent local checks. Do not switch credentials or push directly to the default branch.

## 1. Start the bump branch

- Inspect `git status --short --branch`. Preserve unrelated changes, using a separate worktree if needed. With a verified remote, fetch the default branch and tags and use that branch as the PR base. For local-only work without a remote, use the local default branch (currently `master`).
- Set `helper=.agents/skills/bump-version/scripts/release.py`. Run `python3 "$helper" check` and inspect the current build number in `ChocoPada.swiftpm/Package.swift`. Use the exact target display version as `version` (X.Y.Z, no leading v).
- Create `bump-$version` from the selected base. If the branch or PR exists, inspect and resume it. Never reset a branch or replace an existing tag. For an already merged PR, continue at step 4.

## 2. Update the app and write the changelog

Run `python3 "$helper" prepare "$version"` once on the bump branch. It sets the Swift package's `.iOSApplication` field `displayVersion` to the target and increments the integer `bundleVersion` by one. For example, bumping 1.0.0 (build 1) to 1.0.1 produces build 2. If the target is already in the manifest, finish the existing draft without incrementing again.

The helper creates `CHANGELOG.md` for the first release and preserves earlier entries. Review the commits and diff since the previous tag, or the full history for a first release.

- Describe user-visible effects in English. Cite real short commit IDs in brackets. Keep the generated heading, tree URL and group order. Leave `    + None.` only for empty groups. Include any migration steps in the changes. A metadata-only correction may use a short paragraph.
- Every release, including the first, must end with `## Compatibility` immediately before the tree URL. Keep the output of `python3 "$helper" compatibility` verbatim. It lists all supported workbook schemas, the progress format written by the app, legacy imports and minimum iPadOS. Check legacy imports against the Swift decoders and migration tests. Both `check "$version"` and `notes "$version"` verify this section.
- If the first release already has the target version and no changelog, create `CHANGELOG.md` with `# New in X.Y.Z:`, the changes, the generated Compatibility section and `https://github.com/titsuki/ChocoPada-iPad/tree/X.Y.Z` on its own final line. Substitute the target version and leave the build number unchanged.
- Verify that only `displayVersion` and `bundleVersion` changed in the manifest. Leave the Swift tools version, Swift language version, iOS deployment target, bundle identifier, workbook schemas, content revisions and saved data schema unchanged.
- Run `python3 "$helper" check "$version"`, `python3 Tests/test_release.py -v`, `Tests/run.sh` and `git diff --check`. Report unavailable checks, including any iPad or Apple SDK checks that could not run.

## 3. Review and merge

Inspect the release notes, cited commits and staged diff. Stage only `ChocoPada.swiftpm/Package.swift` and `CHANGELOG.md` for `Bump version to $version` using the exact display version. When authorized, push only the bump branch and open or reuse a PR against the verified default branch with a release summary and test results.

Resolve review findings, rerun checks and verify the reviewed head still matches the PR. Merge only after review, required checks and authorization. If review is pending, report the PR link. Send the reviewed head as `sha` in `PUT /pulls/{number}/merge`. Record the actual merged commit SHA.

## 4. Tag the merged commit and publish

Fetch the default branch and tags again. Verify the merged SHA belongs to the remote default branch with `git merge-base --is-ancestor "$merged" "origin/$base"` where `base` is the verified branch name. In a clean detached worktree at that exact SHA, rerun the version check and tests. Use the merged commit even if the branch has advanced.

With publication authorized, create an annotated tag using `git tag -a "$version" "$merged" -m "Release $version"` and push only `refs/tags/$version` over authenticated HTTPS. On retries, reuse a tag only if it resolves to the merged commit. Verify the remote tag's peeled SHA before publishing. Stop on any discrepancy.

Check `GET /releases/tags/{version}` and existing drafts. If absent, use `POST /releases` with the existing tag as `tag_name` and `name`, the merged SHA as `target_commitish` and the output of `python3 "$helper" notes "$version"` from the verified worktree as `body`. Verify the GitHub Release and report the version, build, PR, merge SHA, tag and release URL. Identify any unpublished steps.
